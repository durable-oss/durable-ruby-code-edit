# frozen_string_literal: true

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

  def test_erb_and_builder_are_templates_where_yield_is_legal
    assert_predicate Document.new("<%= yield %>\n", path: "layout.html.erb"), :valid?
    assert_predicate Document.new("xml.p { yield }\n", path: "feed.builder"), :valid?
    refute_predicate Document.new("yield\n", path: "x.rb"), :valid?
  end

  def test_errors
    doc = Document.new("def (\n")
    refute_predicate doc, :valid?
    refute_empty doc.errors
  end

  def test_line
    doc = Document.new("a\nb\n")
    assert_equal "b", doc.line(2)
    assert_equal "", doc.line(9)
  end

  def test_each_node_walks_in_source_order
    doc = Document.new("a(1, 2)\n")
    ints = doc.each_node.grep(Prism::IntegerNode).map(&:value)
    assert_equal [1, 2], ints
    seen = []
    doc.each_node { |node| seen << node.class }
    assert_equal Prism::ProgramNode, seen.first
  end

  def test_rewrite_leaves_the_document_unchanged
    doc = Document.new("a\n")
    assert_equal("b\n", doc.rewrite { |e| e.replace(0...1, "b") })
    assert_equal "a\n", doc.source
  end
end
