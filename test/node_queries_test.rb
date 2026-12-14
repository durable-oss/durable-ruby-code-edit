# frozen_string_literal: true

class NodeQueriesTest < Minitest::Test
  include DurableRubyCodeEdit

  Q = NodeQueries

  def test_arguments
    assert_equal [], Q.arguments(call("f\n"))
    assert_equal 2, Q.arguments(call("f(a, b: 1)\n")).size
    assert_equal 1, Q.positional_arguments(call("f(a, b: 1)\n")).size
    assert_equal 2, Q.positional_arguments(call("f(a, b)\n")).size
  end

  def test_keyword_and_options_hashes
    assert_kind_of Prism::KeywordHashNode, Q.keyword_hash(call("f(a, b: 1)\n"))
    assert_nil Q.keyword_hash(call("f({ b: 1 })\n"))
    assert_kind_of Prism::HashNode, Q.options_hash(call("f({ b: 1 })\n"))
    assert_nil Q.options_hash(call("f(a)\n"))
  end

  def test_pairs_and_keys
    hash = Q.keyword_hash(call("f(a: 1, \"b\" => 2, c => 3, **d)\n"))
    assert_equal(["a", "b", nil], Q.pairs(hash).map { |pair| Q.key_name(pair) })
    assert_nil Q.key_name(hash.elements.last)
    assert_equal "2", Q.find_pair(hash, "b").value.slice
    assert_nil Q.find_pair(hash, "z")
    assert_equal [], Q.pairs(call("f\n"))
  end

  def test_symbol
    sym = Q.arguments(call("f(:a)\n")).first
    assert Q.symbol?(sym)
    assert Q.symbol?(sym, :a)
    refute Q.symbol?(sym, "b")
    refute Q.symbol?(Q.arguments(call("f(1)\n")).first)
  end

  def test_constant_name
    assert_equal "Foo", Q.constant_name(Document.new("Foo\n").ast.statements.body.first)
    assert_equal "A::B", Q.constant_name(Document.new("::A::B\n").ast.statements.body.first)
    assert_nil Q.constant_name(Document.new("a::B\n").ast.statements.body.first)
    assert_nil Q.constant_name(Document.new("1\n").ast.statements.body.first)
  end

  def test_call_chain
    assert_equal %w[Rails application config x=], Q.call_chain(call("Rails.application.config.x = 1\n"))
    assert_equal %w[a b], Q.call_chain(call("a.b\n"))
  end

  def test_message_through_arguments
    ["r.foo(a, b)\n", "r.foo a, b\n", "r.foo\n"].each do |source|
      node = call(source)
      range = Q.message_through_arguments(node)
      assert_equal source.sub("r.", "").chomp, source.byteslice(range)
    end
  end

  def test_including_makes_the_queries_private_methods
    klass = Class.new { include NodeQueries }
    refute_includes klass.public_instance_methods, :arguments
    assert_equal [], klass.new.send(:arguments, call("f\n"))
  end

  private

  def call(source)
    Document.new(source).ast.statements.body.first
  end
end
