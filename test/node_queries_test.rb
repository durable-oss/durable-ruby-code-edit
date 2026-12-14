# frozen_string_literal: true

class NodeQueriesTest < Minitest::Test
  include DurableRubyCodeEdit

  Q = NodeQueries

  # --- arguments

  def test_arguments
    assert_equal [], Q.arguments(call("f\n"))
    assert_equal 2, Q.arguments(call("f(a, b: 1)\n")).size
    assert_equal 1, Q.positional_arguments(call("f(a, b: 1)\n")).size
    assert_equal 2, Q.positional_arguments(call("f(a, b)\n")).size
  end

  def test_arguments_without_parentheses
    assert_equal %w[a b], Q.arguments(call("f a, b\n")).map(&:slice)
  end

  def test_empty_parentheses
    assert_equal [], Q.arguments(call("f()\n"))
    assert_equal [], Q.positional_arguments(call("f()\n"))
  end

  def test_a_block_argument_is_not_an_argument
    assert_equal %w[a], Q.arguments(call("f(a, &b)\n")).map(&:slice)
    assert_equal [], Q.arguments(call("f(&b)\n"))
  end

  def test_a_literal_block_is_not_an_argument
    assert_equal %w[a], Q.arguments(call("f(a) { |x| x }\n")).map(&:slice)
  end

  def test_splats_are_arguments
    args = Q.arguments(call("f(*a, **b)\n"))
    assert_equal [Prism::SplatNode, Prism::KeywordHashNode], args.map(&:class)
    assert_equal [Prism::SplatNode], Q.positional_arguments(call("f(*a, **b)\n")).map(&:class)
  end

  def test_positional_arguments_with_only_keywords
    assert_equal [], Q.positional_arguments(call("f(a: 1, b: 2)\n"))
  end

  def test_a_braced_hash_is_positional
    assert_equal [Prism::HashNode], Q.positional_arguments(call("f({ a: 1 })\n")).map(&:class)
  end

  def test_arguments_of_an_index_and_an_operator
    assert_equal %w[1 2], Q.arguments(call("a[1, 2]\n")).map(&:slice)
    assert_equal %w[1], Q.arguments(call("a + 1\n")).map(&:slice)
  end

  # --- keyword_hash and options_hash

  def test_keyword_and_options_hashes
    assert_kind_of Prism::KeywordHashNode, Q.keyword_hash(call("f(a, b: 1)\n"))
    assert_nil Q.keyword_hash(call("f({ b: 1 })\n"))
    assert_kind_of Prism::HashNode, Q.options_hash(call("f({ b: 1 })\n"))
    assert_nil Q.options_hash(call("f(a)\n"))
  end

  def test_keyword_hash_without_parentheses
    assert_equal "b: 1, c: 2", Q.keyword_hash(call("f a, b: 1, c: 2\n")).slice
  end

  def test_keyword_hash_of_a_double_splat
    assert_equal "**opts", Q.keyword_hash(call("f(a, **opts)\n")).slice
  end

  def test_keyword_hash_of_a_call_without_arguments
    assert_nil Q.keyword_hash(call("f\n"))
    assert_nil Q.options_hash(call("f\n"))
  end

  def test_options_hash_is_the_keyword_hash_when_there_is_one
    node = call("f(a, b: 1)\n")
    assert_same Q.keyword_hash(node), Q.options_hash(node)
  end

  def test_options_hash_must_be_last
    assert_nil Q.options_hash(call("f({ a: 1 }, b)\n"))
  end

  def test_options_hash_may_be_empty
    assert_kind_of Prism::HashNode, Q.options_hash(call("f({})\n"))
  end

  # --- pairs, key_name, find_pair

  def test_pairs_and_keys
    hash = Q.keyword_hash(call("f(a: 1, \"b\" => 2, c => 3, **d)\n"))
    assert_equal(["a", "b", nil], Q.pairs(hash).map { |pair| Q.key_name(pair) })
    assert_nil Q.key_name(hash.elements.last)
    assert_equal "2", Q.find_pair(hash, "b").value.slice
    assert_nil Q.find_pair(hash, "z")
    assert_equal [], Q.pairs(call("f\n"))
  end

  def test_pairs_of_a_hash_literal
    hash = expression("{ a: 1, **b, c: 2 }\n")
    assert_equal(%w[a c], Q.pairs(hash).map { |pair| Q.key_name(pair) })
  end

  def test_pairs_of_an_empty_hash
    assert_equal [], Q.pairs(expression("{}\n"))
  end

  def test_pairs_of_anything_else
    assert_equal [], Q.pairs(expression("[1, 2]\n"))
    assert_equal [], Q.pairs(nil)
  end

  def test_key_names_of_every_literal_style
    hash = expression("{ a: 1, :b => 2, \"c\": 3, \"d\" => 4, 'e' => 5, :\"f g\" => 6, ключ: 7 }\n")
    assert_equal(["a", "b", "c", "d", "e", "f g", "ключ"], Q.pairs(hash).map { |pair| Q.key_name(pair) })
  end

  def test_key_names_are_unescaped
    hash = expression("{ \"a\\tb\" => 1 }\n")
    assert_equal "a\tb", Q.key_name(Q.pairs(hash).first)
  end

  def test_dynamic_and_non_literal_keys_have_no_name
    hash = expression("{ \"a\#{b}\" => 1, :\"c\#{d}\" => 2, 3 => 4, E => 5, f => 6 }\n")
    assert_equal([nil] * 5, Q.pairs(hash).map { |pair| Q.key_name(pair) })
  end

  def test_key_name_of_something_that_is_not_a_pair
    assert_nil Q.key_name(expression("a\n"))
    assert_nil Q.key_name(nil)
  end

  def test_find_pair_takes_a_symbol
    hash = Q.keyword_hash(call("f(a: 1)\n"))
    assert_equal "1", Q.find_pair(hash, :a).value.slice
  end

  def test_find_pair_matches_string_and_symbol_keys_alike
    hash = expression("{ \"a\" => 1 }\n")
    assert_equal "1", Q.find_pair(hash, "a").value.slice
    assert_equal "1", Q.find_pair(hash, :a).value.slice
  end

  def test_find_pair_returns_the_first_of_duplicate_keys
    hash = expression("{ a: 1, a: 2 }\n")
    assert_equal "1", Q.find_pair(hash, "a").value.slice
  end

  def test_find_pair_in_something_that_is_not_a_hash
    assert_nil Q.find_pair(expression("[a]\n"), "a")
    assert_nil Q.find_pair(nil, "a")
  end

  # --- symbol?

  def test_symbol
    sym = Q.arguments(call("f(:a)\n")).first
    assert Q.symbol?(sym)
    assert Q.symbol?(sym, :a)
    refute Q.symbol?(sym, "b")
    refute Q.symbol?(Q.arguments(call("f(1)\n")).first)
  end

  def test_symbol_takes_a_string_name
    assert Q.symbol?(expression(":a\n"), "a")
  end

  def test_quoted_and_percent_symbols
    assert Q.symbol?(expression(":\"a b\"\n"), "a b")
    assert Q.symbol?(expression("%s(a)\n"), :a)
    assert Q.symbol?(expression(":+\n"), :+)
  end

  def test_interpolated_symbols_are_not_symbol_literals
    refute Q.symbol?(expression(":\"a\#{b}\"\n"))
  end

  def test_strings_and_nil_are_not_symbols
    refute Q.symbol?(expression("\"a\"\n"), "a")
    refute Q.symbol?(nil)
  end

  # --- constant_name

  def test_constant_name
    assert_equal "Foo", Q.constant_name(expression("Foo\n"))
    assert_equal "A::B", Q.constant_name(expression("::A::B\n"))
    assert_nil Q.constant_name(expression("a::B\n"))
    assert_nil Q.constant_name(expression("1\n"))
  end

  def test_constant_name_of_a_deep_path
    assert_equal "ActiveRecord::Migration::Compatibility", Q.constant_name(expression("ActiveRecord::Migration::Compatibility\n"))
  end

  def test_constant_name_of_a_path_on_self
    assert_nil Q.constant_name(expression("self::A\n"))
  end

  def test_constant_name_of_a_path_on_a_method_call
    assert_nil Q.constant_name(expression("foo.bar::Baz\n"))
  end

  def test_constant_writes_have_no_constant_name
    assert_nil Q.constant_name(expression("A = 1\n"))
    assert_nil Q.constant_name(expression("A::B = 1\n"))
  end

  def test_constant_name_of_nil
    assert_nil Q.constant_name(nil)
  end

  # --- call_chain

  def test_heredoc_end
    source = "foo(<<~A, <<~B)\n  a\nA\n  b\nB\nbar\n"
    call = Prism.parse(source).value.statements.body.first
    assert_equal source.index("bar"), NodeQueries.heredoc_end(call)
    assert_nil NodeQueries.heredoc_end(Prism.parse("foo(1)\n").value)
  end

  def test_call_chain
    assert_equal %w[Rails application config x=], Q.call_chain(call("Rails.application.config.x = 1\n"))
    assert_equal %w[a b], Q.call_chain(call("a.b\n"))
  end

  def test_call_chain_of_a_bare_call
    assert_equal %w[foo], Q.call_chain(call("foo\n"))
    assert_equal %w[foo], Q.call_chain(call("foo(1)\n"))
  end

  def test_call_chain_starting_at_a_constant_path
    assert_equal %w[Foo::Bar baz], Q.call_chain(call("Foo::Bar.baz\n"))
    assert_equal %w[Foo new bar], Q.call_chain(call("::Foo.new.bar\n"))
  end

  def test_call_chain_stops_at_a_receiver_that_is_not_a_call_or_constant
    assert_equal %w[foo], Q.call_chain(expression("x = 1; x.foo\n"))
    assert_equal %w[foo], Q.call_chain(call("self.foo\n"))
    assert_equal %w[upcase strip], Q.call_chain(call("\"s\".upcase.strip\n"))
    assert_equal %w[c], Q.call_chain(call("a::B.c\n"))
  end

  def test_call_chain_through_safe_navigation_and_blocks
    assert_equal %w[a b c], Q.call_chain(call("a&.b&.c\n"))
    assert_equal %w[items map first], Q.call_chain(call("items.map { |i| i }.first\n"))
  end

  def test_call_chain_of_an_operator_and_an_index
    assert_equal %w[a +], Q.call_chain(call("a + b\n"))
    assert_equal %w[Foo [] bar], Q.call_chain(call("Foo[1].bar\n"))
  end

  def test_call_chain_of_a_constant_alone
    assert_equal %w[Foo], Q.call_chain(expression("Foo\n"))
    assert_equal [], Q.call_chain(expression("1\n"))
    assert_equal [], Q.call_chain(nil)
  end

  # --- message_through_arguments

  def test_message_through_arguments
    ["r.foo(a, b)\n", "r.foo a, b\n", "r.foo\n"].each do |source|
      node = call(source)
      range = Q.message_through_arguments(node)
      assert_equal source.sub("r.", "").chomp, source.byteslice(range)
    end
  end

  def test_message_through_arguments_for_many_call_shapes
    {
      "foo(a)" => "foo(a)",
      "r.foo()" => "foo()",
      "r&.foo(a)" => "foo(a)",
      "r::foo(a)" => "foo(a)",
      "r.foo(a) { |x| x }" => "foo(a)",
      "r.foo a do |x| x end" => "foo a",
      "r.foo { }" => "foo",
      "r.foo(a, &b)" => "foo(a, &b)",
      "r.foo a, &b" => "foo a, &b",
      "r.foo &b" => "foo &b",
      "r.foo(&b)" => "foo(&b)",
      "r.foo = 1" => "foo = 1",
      "r[1]" => "[1]",
      "r[1] = 2" => "[1] = 2",
      "r.(1)" => "(1)",
      "r + 1" => "+ 1",
      "-r" => "-",
      "r.foo(\n  a,\n  b\n)" => "foo(\n  a,\n  b\n)",
      "r.foo a,\n  b" => "foo a,\n  b",
      "r.ünï(ö)" => "ünï(ö)"
    }.each do |source, expected|
      range = Q.message_through_arguments(call("#{source}\n"))
      assert_equal expected, source.byteslice(range), source
    end
  end

  def test_message_through_arguments_rewrites_a_call
    doc = Document.new("user.update_attributes(name: 'x') { }\n")
    node = doc.ast.statements.body.first
    out = doc.rewrite { |e| e.replace(Q.message_through_arguments(node), "update(name: 'y')") }
    assert_equal "user.update(name: 'y') { }\n", out
  end

  # --- module shape

  def test_including_makes_the_queries_private_methods
    klass = Class.new { include NodeQueries }
    refute_includes klass.public_instance_methods, :arguments
    assert_equal [], klass.new.send(:arguments, call("f\n"))
  end

  def test_every_query_is_a_module_function
    queries = %i[arguments keyword_hash positional_arguments key_name pairs find_pair options_hash symbol?
                 constant_name call_chain message_through_arguments heredoc_end]
    assert_equal queries.sort, Q.singleton_methods.sort
    assert_equal queries.sort, Q.private_instance_methods(false).sort
  end

  private

  def call(source)
    expression(source)
  end

  def expression(source)
    Document.new(source).ast.statements.body.last
  end
end
