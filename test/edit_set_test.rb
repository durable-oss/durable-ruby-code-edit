# frozen_string_literal: true

class EditSetTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_remove_lines_deletes_a_line_left_holding_only_a_comment
    assert_equal "a\nc\n", edited("a\n  b # note\nc\n") { |e| e.remove_lines(4...5) }
  end

  def test_remove_lines_keeps_other_code_on_the_line
    assert_equal "x; \n", edited("x; b\n") { |e| e.remove_lines(3...4) }
  end

  def test_remove_lines_handles_a_last_line_without_newline
    assert_equal "a\n", edited("a\nb") { |e| e.remove_lines(2...3) }
  end

  def test_remove_lines_on_the_first_line
    assert_equal "b\n", edited("a\nb\n") { |e| e.remove_lines(0...1) }
  end

  def test_inclusive_ranges_include_their_end
    assert_equal "Zc", edited("abc") { |e| e.replace(0..1, "Z") }
  end

  def test_insert_before_and_after
    out = edited("abc") do |e|
      e.insert_before(1...2, "<")
      e.insert_after(1...2, ">")
    end
    assert_equal "a<b>c", out
  end

  def test_targets_may_be_nodes_and_locations
    doc = Document.new("foo(1)\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) }
    assert_equal("bar(2)\n", doc.rewrite do |e|
      e.replace(call.message_loc, "bar")
      e.replace(call.arguments.arguments.first, "2")
    end)
  end

  def test_unsupported_targets_are_rejected
    assert_raises(ArgumentError) { EditSet.new("abc").replace(1, "x") }
  end

  def test_empty
    set = EditSet.new("abc")
    assert_predicate set, :empty?
    set.remove(0...1)
    refute_predicate set, :empty?
  end

  def test_rename_key_keeps_the_key_style
    source = "f(a: 1, :b => 2, \"c\": 3, \"d\" => 4)\n"
    expected = "f(x: 1, :x => 2, \"x\": 3, \"x\" => 4)\n"
    assert_equal expected, edit_call(source) { |e, call|
      NodeQueries.pairs(NodeQueries.keyword_hash(call)).each { |pair| e.rename_key(pair, "x") }
    }
  end

  def test_remove_list_element
    source = "f(a, b, c)\n"
    assert_equal "f(b, c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[0]) }
    assert_equal "f(a, c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[1]) }
    assert_equal "f(a, b)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[2]) }
    assert_equal "f()\n", edit_call("f(a)\n") { |e, call| e.remove_list_element(args(call), args(call)[0]) }
  end

  def test_remove_list_elements
    source = "f(a, b, c, d)\n"
    assert_equal "f(a, d)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), args(call)[1..2]) }
    assert_equal "f(a, b, d)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), [args(call)[2]]) }
  end

  private

  def edited(source)
    set = EditSet.new(source)
    yield set
    Rewriter.apply(source, [set]).first
  end

  def edit_call(source)
    doc = Document.new(source)
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) }
    doc.rewrite { |e| yield e, call }
  end

  def args(call)
    NodeQueries.arguments(call)
  end
end
