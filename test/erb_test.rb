# frozen_string_literal: true

class ErbTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_transform_keeps_offsets_and_parses
    template = "<h1>Ünï <%= @post.title %></h1>\n<%# note %>\n<% if a -%>\n  <%== raw %>\n<% end %>\n<%%= lit %>\n"
    ruby = Erb.to_ruby(template)
    assert_equal template.bytesize, ruby.bytesize
    assert_empty Prism.parse(ruby).errors
    refute_includes ruby, "note"
    refute_includes ruby, "lit"
  end

  # Delimiters become spaces; the % of each closing %> becomes ;.
  def test_each_kind_of_tag
    assert_equal "   a ; ", Erb.to_ruby("<% a %>")
    assert_equal "    a ; ", Erb.to_ruby("<%= a %>")
    assert_equal "     a ; ", Erb.to_ruby("<%== a %>")
    assert_equal "    a  ; ", Erb.to_ruby("<%- a -%>")
    assert_equal "    a  ; ", Erb.to_ruby("<%= a -%>")
    assert_equal "          ", Erb.to_ruby("<%# a b %>")
  end

  def test_tags_without_spaces
    assert_equal "  a; ", Erb.to_ruby("<%a%>")
    assert_equal "   a; ", Erb.to_ruby("<%=a%>")
    assert_equal "    a; ", Erb.to_ruby("<%==a%>")
  end

  def test_empty_tags
    assert_equal "   ; ", Erb.to_ruby("<%-%>")
    assert_equal "   ; ", Erb.to_ruby("<%=%>")
    assert_equal "     ", Erb.to_ruby("<%#%>")
  end

  def test_an_escaped_tag_is_text
    assert_equal "        ", Erb.to_ruby("<%% a %>")
    assert_equal "             b ; ", Erb.to_ruby("<%% a %> <%= b %>")
  end

  def test_a_minus_inside_the_code_is_kept
    assert_equal "   a - b ; ", Erb.to_ruby("<% a - b %>")
    assert_equal "   a -b ; ", Erb.to_ruby("<% a -b %>")
  end

  def test_template_text_becomes_spaces_and_newlines_stay
    assert_equal "     \n   \n", Erb.to_ruby("hello\nyou\n")
    assert_equal "", Erb.to_ruby("")
  end

  def test_carriage_returns_in_text_become_spaces
    assert_equal "  \n   x ;  \n", Erb.to_ruby("a\r\n<% x %>\r\n")
  end

  def test_multibyte_text_becomes_one_space_per_byte
    template = "é<%= x %>"
    ruby = Erb.to_ruby(template)
    assert_equal "      x ; ", ruby
    assert_equal template.bytesize, ruby.bytesize
  end

  def test_multibyte_code_is_kept
    assert_equal "    'ünï' ; ", Erb.to_ruby("<%= 'ünï' %>")
  end

  def test_the_template_encoding_is_kept
    assert_equal Encoding::UTF_8, Erb.to_ruby("é<%= 'é' %>").encoding
    assert_equal Encoding::BINARY, Erb.to_ruby("<%= a %>".b).encoding
    assert_predicate Erb.to_ruby("é<%= 'é' %>"), :valid_encoding?
  end

  def test_the_template_is_not_modified
    template = +"<p><%= a %></p>"
    Erb.to_ruby(template)
    assert_equal "<p><%= a %></p>", template
  end

  def test_multi_line_tags
    template = "<%\n  a = 1\n  b = 2\n%>\n"
    assert_equal "  \n  a = 1\n  b = 2\n; \n", Erb.to_ruby(template)
  end

  def test_unclosed_tag_is_left_as_text
    assert_equal "      \n", Erb.to_ruby("<% a %\n")
  end

  def test_an_unclosed_tag_after_a_closed_one
    assert_equal "   a ;      ", Erb.to_ruby("<% a %> <% b")
  end

  def test_a_tag_opener_at_the_very_end
    assert_equal "  ", Erb.to_ruby("<%")
    assert_equal "   ", Erb.to_ruby("<%=")
    assert_equal "   ", Erb.to_ruby("<%%")
  end

  def test_a_lone_close_is_text
    assert_equal "      ", Erb.to_ruby("a %> b")
  end

  def test_code_lands_at_the_same_offsets
    template = "<ul>\n<% items.each do |item| %>\n  <li><%= item.name %></li>\n<% end %>\n</ul>\n"
    ruby = Erb.to_ruby(template)
    %w[items.each item.name end].each do |code|
      assert_equal template.b.index(code), ruby.b.index(code)
    end
    assert_empty Prism.parse(ruby).errors
  end

  def test_blocks_and_conditionals_across_tags_parse
    template = <<~ERB
      <% if user %>
        <%= link_to user.name, user %>
      <% elsif admin -%>
        <%== admin.badge %>
      <% else %>
        <%# nobody %>
      <% end %>
      <%= form_with model: post do |f| %>
        <%= f.text_field :title %>
      <% end %>
    ERB
    assert_empty Prism.parse(Erb.to_ruby(template)).errors
  end

  def test_edits_apply_to_the_template
    template = "<p><%= post.created_at.to_s(:short) %></p>\n"
    doc = Document.new(template, path: "show.html.erb")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :to_s }
    out = doc.rewrite { |e| e.replace(call.message_loc, "to_fs") }
    assert_equal "<p><%= post.created_at.to_fs(:short) %></p>\n", out
  end

  # Random templates: the output keeps every byte offset, keeps newlines
  # where they were, and holds only template bytes, spaces, and the ;
  # written over each closing %.
  def test_random_templates_keep_their_shape
    random = Random.new(1)
    pieces = ["<p>", "</p>", "\n", "é", "<% a %>", "<%= b(1) %>", "<%== c %>", "<%- d -%>", "<%# e %>",
              "<%% f %>", "%>", "<%", "-", "=", "%", "#", "<% x = 1\n y %>", "\r\n"]
    500.times do
      template = Array.new(random.rand(0..12)) { pieces.sample(random: random) }.join
      ruby = Erb.to_ruby(template)
      assert_equal template.bytesize, ruby.bytesize, template.inspect
      t = template.b
      r = ruby.b
      t.bytesize.times do |i|
        if t.getbyte(i) == 10
          assert_equal 10, r.getbyte(i), "newline moved in #{template.inspect}"
        else
          assert_includes [t.getbyte(i), 32, (t[i] == "%" ? 59 : 32)], r.getbyte(i), "byte #{i} of #{template.inspect}"
        end
      end
    end
  end

  # Templates built only from well-formed tags always parse.
  def test_random_well_formed_templates_parse
    random = Random.new(2)
    pieces = ["<p>text</p>\n", "<%= a %>", "<% b %>\n", "<%- c -%>\n", "<%# comment %>", "<%== d %>",
              "<%% escaped %>", "<% if e %>x<% end %>", "<% [1].each do |i| %><%= i %><% end %>\n"]
    300.times do
      template = Array.new(random.rand(0..8)) { pieces.sample(random: random) }.join
      assert_empty Prism.parse(Erb.to_ruby(template)).errors, template
    end
  end
end
