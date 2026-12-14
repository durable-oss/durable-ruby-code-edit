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

  def test_unclosed_tag_is_left_as_text
    assert_equal "      \n", Erb.to_ruby("<% a %\n")
  end

  def test_edits_apply_to_the_template
    template = "<p><%= post.created_at.to_s(:short) %></p>\n"
    doc = Document.new(template, path: "show.html.erb")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :to_s }
    out = doc.rewrite { |e| e.replace(call.message_loc, "to_fs") }
    assert_equal "<p><%= post.created_at.to_fs(:short) %></p>\n", out
  end
end
