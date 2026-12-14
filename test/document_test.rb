# frozen_string_literal: true

require "minitest/mock"

class DocumentTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_ruby_source_is_the_source_for_plain_ruby
    doc = Document.new("a = 1\n", path: "x.rb")
    refute_predicate doc, :erb?
    refute_predicate doc, :template?
    assert_same doc.source, doc.ruby_source
    assert_predicate doc, :valid?
    assert_kind_of Prism::ProgramNode, doc.ast
  end

  def test_the_default_path
    doc = Document.new("a\n")
    assert_equal "(string)", doc.path
    refute_predicate doc, :erb?
    refute_predicate doc, :template?
  end

  def test_the_source_is_kept_as_given
    source = +"a = 1\n"
    assert_same source, Document.new(source).source
  end

  def test_result_is_the_prism_parse_result
    doc = Document.new("a = 1\n")
    assert_kind_of Prism::ParseResult, doc.result
    assert_same doc.result.value, doc.ast
  end

  def test_erb_is_decided_by_the_path_suffix
    assert_predicate Document.new("", path: "show.html.erb"), :erb?
    assert_predicate Document.new("", path: "x.erb"), :erb?
    refute_predicate Document.new("", path: "x.erb.rb"), :erb?
    refute_predicate Document.new("", path: "erb"), :erb?
    refute_predicate Document.new("", path: "x.ERB"), :erb?
  end

  def test_an_erb_documents_ruby_source_is_the_transformed_template
    template = "<p><%= a %></p>\n"
    doc = Document.new(template, path: "x.html.erb")
    assert_equal Erb.to_ruby(template), doc.ruby_source
    assert_equal template, doc.source
    assert_equal template.bytesize, doc.ruby_source.bytesize
  end

  def test_builder_files_are_templates_but_not_erb
    doc = Document.new("xml.p { yield }\n", path: "feed.atom.builder")
    assert_predicate doc, :template?
    refute_predicate doc, :erb?
    assert_same doc.source, doc.ruby_source
  end

  def test_erb_and_builder_are_templates_where_yield_is_legal
    assert_predicate Document.new("<%= yield %>\n", path: "layout.html.erb"), :valid?
    assert_predicate Document.new("xml.p { yield }\n", path: "feed.builder"), :valid?
    refute_predicate Document.new("yield\n", path: "x.rb"), :valid?
  end

  def test_yield_in_a_plain_ruby_file_is_an_error
    doc = Document.new("yield\n", path: "x.rb")
    assert_equal [:invalid_yield], doc.errors.map(&:type)
  end

  def test_a_template_still_reports_other_errors
    doc = Document.new("<% yield %>\n<% 1 + %>\n", path: "x.html.erb")
    refute_predicate doc, :valid?
    refute_empty doc.errors
    refute_includes doc.errors.map(&:type), :invalid_yield
  end

  def test_errors
    doc = Document.new("def (\n")
    refute_predicate doc, :valid?
    refute_empty doc.errors
    assert(doc.errors.all?(Prism::ParseError))
  end

  def test_an_empty_source_is_valid
    doc = Document.new("")
    assert_predicate doc, :valid?
    assert_equal [], doc.errors
    assert_equal [Prism::ProgramNode, Prism::StatementsNode], doc.each_node.map(&:class)
  end

  def test_subclasses_can_treat_more_files_as_erb
    fixture = Class.new(Document) do
      def erb?
        super || path.end_with?(".yml")
      end
    end
    doc = fixture.new("name: <%= user.name %>\n", path: "users.yml")
    assert_predicate doc, :erb?
    assert_predicate doc, :template?
    assert_predicate doc, :valid?
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :name }
    assert_equal("name: <%= user.full_name %>\n", doc.rewrite { |e| e.replace(call.message_loc, "full_name") })
  end

  # Prism before partial_script rejects the option with ArgumentError; the
  # document then parses without it and filters the yield error itself.
  def test_templates_parse_on_prism_without_partial_script
    real = Prism.method(:parse)
    calls = []
    fake = lambda do |source, **options|
      calls << options
      raise ArgumentError, "unknown keyword: :partial_script" if options.key?(:partial_script)

      real.call(source, **options)
    end
    doc = Prism.stub(:parse, fake) { Document.new("<%= yield %>\n", path: "layout.html.erb") }
    assert_equal [{ filepath: "layout.html.erb", partial_script: true }, { filepath: "layout.html.erb" }], calls
    assert_predicate doc, :valid?
    assert_kind_of Prism::ProgramNode, doc.ast
  end

  def test_plain_ruby_is_parsed_without_partial_script
    real = Prism.method(:parse)
    calls = []
    fake = lambda do |source, **options|
      calls << options
      real.call(source, **options)
    end
    Prism.stub(:parse, fake) { Document.new("a\n", path: "x.rb") }
    assert_equal [{ filepath: "x.rb" }], calls
  end

  def test_line
    doc = Document.new("a\nb\n")
    assert_equal "a", doc.line(1)
    assert_equal "b", doc.line(2)
    assert_equal "", doc.line(3)
    assert_equal "", doc.line(9)
  end

  def test_line_numbers_below_one_are_empty
    doc = Document.new("a\nb\n")
    assert_equal "", doc.line(0)
    assert_equal "", doc.line(-1)
  end

  def test_line_strips_crlf_and_handles_a_missing_final_newline
    doc = Document.new("a\r\nb")
    assert_equal "a", doc.line(1)
    assert_equal "b", doc.line(2)
  end

  def test_line_keeps_blank_lines_and_indentation
    doc = Document.new("\n  x\n")
    assert_equal "", doc.line(1)
    assert_equal "  x", doc.line(2)
  end

  def test_line_reads_the_template_not_the_ruby
    doc = Document.new("<p><%= a %></p>\n", path: "x.html.erb")
    assert_equal "<p><%= a %></p>", doc.line(1)
  end

  def test_line_numbers_match_prism
    doc = Document.new("a = 1\nfoo(\n  bar\n)\n")
    bar = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :bar }
    assert_equal "  bar", doc.line(bar.location.start_line)
  end

  def test_each_node_walks_in_source_order
    doc = Document.new("a(1, 2)\n")
    ints = doc.each_node.grep(Prism::IntegerNode).map(&:value)
    assert_equal [1, 2], ints
    seen = []
    doc.each_node { |node| seen << node.class }
    assert_equal Prism::ProgramNode, seen.first
  end

  def test_each_node_is_depth_first_through_nesting
    doc = Document.new("[1, [2, 3], { 4 => 5 }, f(6) { 7 }, 8]\n")
    assert_equal (1..8).to_a, doc.each_node.grep(Prism::IntegerNode).map(&:value)
  end

  def test_each_node_visits_each_node_once
    doc = Document.new(<<~RUBY)
      class Foo < Bar
        def call(a, b = 1, *c, d:, **e, &f)
          x = [a, b].map { |v| v * 2 } if c.any?
          { d: d, e: e }.merge(f.call) rescue nil
        end
      end
    RUBY
    nodes = doc.each_node.to_a
    assert_equal nodes.size, nodes.uniq(&:object_id).size
    assert_equal count_nodes(doc.ast), nodes.size
  end

  def test_each_node_lists_parents_before_children
    doc = Document.new("def a\n  b(c)\nend\n")
    nodes = doc.each_node.to_a
    nodes.each_with_index do |node, i|
      node.compact_child_nodes.each { |child| assert_operator nodes.index(child), :>, i }
    end
  end

  def test_each_node_without_a_block_is_an_enumerator
    assert_kind_of Enumerator, Document.new("a\n").each_node
  end

  def test_each_node_in_a_template
    doc = Document.new("<% a %><%= b %>\n", path: "x.html.erb")
    assert_equal(%i[a b], doc.each_node.grep(Prism::CallNode).map(&:name))
  end

  def test_edit_set_is_empty_and_uses_the_ruby_offsets
    doc = Document.new("<%\n  foo\n%>\n", path: "x.html.erb")
    set = doc.edit_set
    assert_predicate set, :empty?
    foo = doc.each_node.find { |n| n.is_a?(Prism::CallNode) }
    set.remove_lines(foo)
    assert_equal [Edit.new(3, 9, "")], set.edits
  end

  def test_rewrite_leaves_the_document_unchanged
    doc = Document.new("a\n")
    assert_equal("b\n", doc.rewrite { |e| e.replace(0...1, "b") })
    assert_equal "a\n", doc.source
  end

  def test_rewrite_with_no_edits_returns_the_source
    doc = Document.new("a = 1 # c\n")
    out = doc.rewrite { |_| nil }
    assert_equal doc.source, out
    refute_same doc.source, out
  end

  def test_rewrite_applies_to_the_template_text
    template = "<h1><%= title.upcase %></h1>\n<%# keep %>\n"
    doc = Document.new(template, path: "x.html.erb")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :upcase }
    assert_equal("<h1><%= title.titleize %></h1>\n<%# keep %>\n", doc.rewrite do |e|
      e.replace(call.message_loc, "titleize")
    end)
  end

  def test_rewrite_result_parses_again_for_further_edits
    doc = Document.new("a.foo.bar\n")
    foo = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :foo }
    once = Document.new(doc.rewrite { |e| e.replace(foo.message_loc, "baz") })
    bar = once.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :bar }
    assert_equal("a.baz.qux\n", once.rewrite { |e| e.replace(bar.message_loc, "qux") })
  end

  private

  def count_nodes(node)
    1 + node.compact_child_nodes.sum { |child| count_nodes(child) }
  end
end
