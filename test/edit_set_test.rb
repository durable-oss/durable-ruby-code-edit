# frozen_string_literal: true

class EditSetTest < Minitest::Test
  include DurableRubyCodeEdit

  # --- recording edits

  def test_a_new_set_is_empty
    set = EditSet.new("abc")
    assert_predicate set, :empty?
    assert_equal [], set.edits
  end

  def test_empty
    set = EditSet.new("abc")
    assert_predicate set, :empty?
    set.remove(0...1)
    refute_predicate set, :empty?
  end

  def test_each_method_records_one_edit
    set = EditSet.new("abcdef")
    set.replace(0...1, "A")
    set.remove(1...2)
    set.insert_before(2...4, "<")
    set.insert_after(2...4, ">")
    expected = [Edit.new(0, 1, "A"), Edit.new(1, 2, ""), Edit.new(2, 2, "<"), Edit.new(4, 4, ">")]
    assert_equal expected, set.edits
  end

  def test_edits_keep_the_order_they_were_recorded_in
    set = EditSet.new("abc")
    set.replace(2...3, "c")
    set.replace(0...1, "a")
    assert_equal [2, 0], set.edits.map(&:start_offset)
  end

  def test_text_is_converted_to_a_string
    set = EditSet.new("abc")
    set.replace(0...1, nil)
    set.replace(1...2, :sym)
    set.insert_before(2...2, 42)
    set.insert_after(2...3, nil)
    assert_equal ["", "sym", "42", ""], set.edits.map(&:text)
  end

  def test_recording_does_not_check_for_overlap
    set = EditSet.new("abc")
    set.replace(0...2, "x")
    set.replace(1...3, "y")
    assert_equal 2, set.edits.size
  end

  # --- targets

  def test_exclusive_ranges_end_before_their_end
    assert_equal [Edit.new(1, 3, "")], recorded("abcd") { |e| e.remove(1...3) }
  end

  def test_inclusive_ranges_include_their_end
    assert_equal "Zc", edited("abc") { |e| e.replace(0..1, "Z") }
    assert_equal [Edit.new(1, 3, "")], recorded("abcd") { |e| e.remove(1..2) }
  end

  def test_an_empty_range_is_an_insertion_point
    assert_equal "aXbc", edited("abc") { |e| e.replace(1...1, "X") }
  end

  def test_targets_may_be_nodes_and_locations
    doc = Document.new("foo(1)\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) }
    assert_equal("bar(2)\n", doc.rewrite do |e|
      e.replace(call.message_loc, "bar")
      e.replace(call.arguments.arguments.first, "2")
    end)
  end

  def test_a_node_target_covers_the_whole_node
    doc = Document.new("x = foo(1, 2) + 3\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :foo }
    assert_equal("x = bar + 3\n", doc.rewrite { |e| e.replace(call, "bar") })
  end

  def test_insert_before_and_after_a_node
    doc = Document.new("a + b\n")
    b = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :b }
    assert_equal("a + (b)\n", doc.rewrite do |e|
      e.insert_before(b, "(")
      e.insert_after(b, ")")
    end)
  end

  def test_insert_before_and_after_a_location
    doc = Document.new("foo(1)\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) }
    assert_equal("self.foo!(1)\n", doc.rewrite do |e|
      e.insert_before(call.message_loc, "self.")
      e.insert_after(call.message_loc, "!")
    end)
  end

  def test_insert_before_and_after
    out = edited("abc") do |e|
      e.insert_before(1...2, "<")
      e.insert_after(1...2, ">")
    end
    assert_equal "a<b>c", out
  end

  def test_unsupported_targets_are_rejected
    assert_raises(ArgumentError) { EditSet.new("abc").replace(1, "x") }
    assert_raises(ArgumentError) { EditSet.new("abc").remove("a") }
    assert_raises(ArgumentError) { EditSet.new("abc").insert_before(nil, "x") }
    assert_raises(ArgumentError) { EditSet.new("abc").insert_after([0, 1], "x") }
    assert_raises(ArgumentError) { EditSet.new("abc").remove_lines(:a) }
  end

  def test_ranges_without_integer_ends_are_rejected
    set = EditSet.new("abc")
    error = assert_raises(ArgumentError) { set.replace(1.., "x") }
    assert_match(/integer ends/, error.message)
    assert_raises(ArgumentError) { set.replace(..1, "x") }
    assert_raises(ArgumentError) { set.remove(0.0...1.0) }
    assert_raises(ArgumentError) { set.remove("a".."b") }
    assert_predicate set, :empty?
  end

  # --- remove_lines

  def test_remove_lines_deletes_a_line_left_holding_only_a_comment
    assert_equal "a\nc\n", edited("a\n  b # note\nc\n") { |e| e.remove_lines(4...5) }
  end

  def test_remove_lines_keeps_other_code_on_the_line
    assert_equal "x; \n", edited("x; b\n") { |e| e.remove_lines(3...4) }
  end

  def test_remove_lines_keeps_code_after_the_target
    assert_equal "; x\n", edited("b; x\n") { |e| e.remove_lines(0...1) }
  end

  def test_remove_lines_keeps_code_after_the_target_even_with_a_comment
    assert_equal "; x # c\n", edited("b; x # c\n") { |e| e.remove_lines(0...1) }
  end

  def test_remove_lines_takes_the_heredoc_bodies_a_statement_opens
    [
      ["foo(<<~EOS)\n  body\nEOS\nbar\n", "bar\n"],
      ["x = <<~A + <<~B\n  a\nA\n  b\nB\ny = 1\n", "y = 1\n"],
      ["s = <<~E.strip\n  hi\nE", ""]
    ].each do |source, expected|
      doc = Document.new(source)
      statement = doc.ast.statements.body.first
      assert_equal(expected, doc.rewrite { |e| e.remove_lines(statement) })
    end
  end

  def test_remove_lines_handles_a_last_line_without_newline
    assert_equal "a\n", edited("a\nb") { |e| e.remove_lines(2...3) }
  end

  def test_remove_lines_on_the_first_line
    assert_equal "b\n", edited("a\nb\n") { |e| e.remove_lines(0...1) }
  end

  def test_remove_lines_on_the_only_line
    assert_equal "", edited("abc\n") { |e| e.remove_lines(0...3) }
    assert_equal "", edited("abc") { |e| e.remove_lines(0...3) }
  end

  def test_remove_lines_takes_the_indentation
    assert_equal "a\nc\n", edited("a\n    b\nc\n") { |e| e.remove_lines(6...7) }
    assert_equal "a\nc\n", edited("a\n\t\tb\nc\n") { |e| e.remove_lines(4...5) }
  end

  def test_remove_lines_takes_trailing_whitespace
    assert_equal "a\nc\n", edited("a\nb   \nc\n") { |e| e.remove_lines(2...3) }
  end

  def test_remove_lines_with_crlf_line_endings
    assert_equal "a\r\nc\r\n", edited("a\r\nb\r\nc\r\n") { |e| e.remove_lines(3...4) }
  end

  def test_remove_lines_leaves_blank_lines_around_the_target
    assert_equal "a\n\n\nc\n", edited("a\n\nb\n\nc\n") { |e| e.remove_lines(3...4) }
  end

  def test_remove_lines_across_several_lines
    source = "a\nfoo(\n  1\n)\nb\n"
    assert_equal "a\nb\n", edited(source) { |e| e.remove_lines(2...12) }
  end

  def test_remove_lines_across_several_lines_with_code_after
    source = "a\nfoo(\n  1\n).bar\nb\n"
    assert_equal "a\n.bar\nb\n", edited(source) { |e| e.remove_lines(2...12) }
  end

  def test_remove_lines_with_an_empty_target_on_a_blank_line
    assert_equal "x\n", edited("x\n\n") { |e| e.remove_lines(2...2) }
  end

  def test_remove_lines_uses_byte_offsets_with_multibyte_text
    source = "é = 1\nfoo\nü = 2\n"
    first = source.b.index("foo")
    assert_equal "é = 1\nü = 2\n", edited(source) { |e| e.remove_lines(first...(first + 3)) }
  end

  def test_remove_lines_for_adjacent_lines_in_one_set
    out = edited("a\nb\nc\nd\n") do |e|
      e.remove_lines(2...3)
      e.remove_lines(4...5)
    end
    assert_equal "a\nd\n", out
  end

  def test_remove_lines_with_a_node_inside_a_method
    doc = Document.new(<<~RUBY)
      def show
        logger.debug "hi" # noisy
        render :show
      end
    RUBY
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :debug }
    assert_equal("def show\n  render :show\nend\n", doc.rewrite { |e| e.remove_lines(call) })
  end

  def test_remove_lines_keeps_a_line_with_other_statements
    doc = Document.new("a = 1; puts a\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :puts }
    assert_equal("a = 1; \n", doc.rewrite { |e| e.remove_lines(call) })
  end

  def test_remove_lines_in_a_template_treats_tags_as_code
    doc = Document.new("<%\n  foo\n%>\n<p><% bar %></p>\n", path: "x.html.erb")
    foo = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :foo }
    bar = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :bar }
    out = doc.rewrite do |e|
      e.remove_lines(foo)
      e.remove_lines(bar)
    end
    assert_equal "<%\n%>\n<p><%  %></p>\n", out
  end

  # --- rename_key

  def test_rename_key_keeps_the_key_style
    source = "f(a: 1, :b => 2, \"c\": 3, \"d\" => 4)\n"
    expected = "f(x: 1, :x => 2, \"x\": 3, \"x\" => 4)\n"
    assert_equal expected, edit_call(source) { |e, call|
      NodeQueries.pairs(NodeQueries.keyword_hash(call)).each { |pair| e.rename_key(pair, "x") }
    }
  end

  def test_rename_key_with_other_quotes
    source = "f('a' => 1, :\"b\" => 2, :'c' => 3)\n"
    expected = "f('x' => 1, :\"x\" => 2, :'x' => 3)\n"
    assert_equal expected, edit_call(source) { |e, call|
      NodeQueries.pairs(NodeQueries.keyword_hash(call)).each { |pair| e.rename_key(pair, "x") }
    }
  end

  def test_rename_key_in_a_braced_hash
    doc = Document.new("h = { old: 1, keep: 2 }\n")
    hash = doc.each_node.find { |n| n.is_a?(Prism::HashNode) }
    pair = NodeQueries.find_pair(hash, "old")
    assert_equal("h = { new: 1, keep: 2 }\n", doc.rewrite { |e| e.rename_key(pair, "new") })
  end

  def test_rename_key_with_multibyte_names
    source = "f(ключ: 1, b: 2)\n"
    assert_equal "f(schlüssel: 1, b: 2)\n", edit_call(source) { |e, call|
      e.rename_key(NodeQueries.find_pair(NodeQueries.keyword_hash(call), "ключ"), "schlüssel")
    }
  end

  def test_rename_key_keeps_the_value_and_spacing
    source = "f(a:   [1,\n  2], b:2)\n"
    assert_equal "f(z:   [1,\n  2], b:2)\n", edit_call(source) { |e, call|
      e.rename_key(NodeQueries.pairs(NodeQueries.keyword_hash(call)).first, "z")
    }
  end

  # --- remove_list_element

  def test_remove_list_element
    source = "f(a, b, c)\n"
    assert_equal "f(b, c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[0]) }
    assert_equal "f(a, c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[1]) }
    assert_equal "f(a, b)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[2]) }
    assert_equal "f()\n", edit_call("f(a)\n") { |e, call| e.remove_list_element(args(call), args(call)[0]) }
  end

  def test_remove_list_element_without_spaces
    source = "f(a,b,c)\n"
    assert_equal "f(b,c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[0]) }
    assert_equal "f(a,c)\n", edit_call(source) { |e, call| e.remove_list_element(args(call), args(call)[1]) }
  end

  def test_remove_list_element_of_an_array
    doc = Document.new("[1, 2, 3]\n")
    array = doc.ast.statements.body.first
    assert_equal("[1, 3]\n", doc.rewrite { |e| e.remove_list_element(array.elements, array.elements[1]) })
  end

  def test_remove_list_element_of_a_hash
    doc = Document.new("{ a: 1, b: 2 }\n")
    hash = doc.ast.statements.body.first
    assert_equal("{ a: 1 }\n", doc.rewrite { |e| e.remove_list_element(hash.elements, hash.elements[1]) })
  end

  def test_remove_list_element_of_a_keyword_hash_leaves_positional_arguments
    source = "f(x, a: 1, b: 2)\n"
    assert_equal "f(x, b: 2)\n", edit_call(source) { |e, call|
      pairs = NodeQueries.pairs(NodeQueries.keyword_hash(call))
      e.remove_list_element(pairs, pairs.first)
    }
  end

  def test_remove_list_element_across_lines
    source = "[\n  a,\n  b,\n  c,\n]\n"
    doc = Document.new(source)
    array = doc.ast.statements.body.first
    els = array.elements
    assert_equal("[\n  b,\n  c,\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[0]) })
    assert_equal("[\n  a,\n  c,\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[1]) })
    assert_equal("[\n  a,\n  b,\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[2]) })
  end

  def test_remove_list_element_takes_its_own_comment_and_leaves_its_neighbours
    source = "[\n  a, # ay\n  b, # bee\n  c, # see\n]\n"
    doc = Document.new(source)
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  a, # ay\n  c, # see\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[1]) })
    assert_equal("[\n  b, # bee\n  c, # see\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[0]) })
  end

  def test_remove_list_element_last_leaves_the_comment_before_it
    source = "[\n  a, # first\n  b, # second\n  c # third\n]\n"
    doc = Document.new(source)
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  a, # first\n  b # second\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[2]) })
    assert_equal("[\n  a # first\n]\n", doc.rewrite { |e| e.remove_list_elements(els, els[1..]) })
  end

  def test_remove_list_element_last_keeps_a_trailing_comma_style
    source = "[\n  a, # ay\n  b, # bee\n  c, # see\n]\n"
    doc = Document.new(source)
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  a, # ay\n  b, # bee\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[2]) })
  end

  def test_remove_list_element_last_sharing_a_line
    doc = Document.new("[\n  a,\n  b, c\n]\n")
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  a,\n  b\n]\n", doc.rewrite { |e| e.remove_list_element(els, els[2]) })
  end

  def test_remove_list_element_rejects_an_element_from_elsewhere
    doc = Document.new("f(a, b)\ng(c)\n")
    f, g = doc.ast.statements.body
    set = doc.edit_set
    assert_raises(ArgumentError) { set.remove_list_element(args(f), args(g).first) }
    assert_predicate set, :empty?
  end

  # --- remove_list_elements

  def test_remove_list_elements
    source = "f(a, b, c, d)\n"
    assert_equal "f(a, d)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), args(call)[1..2]) }
    assert_equal "f(a, b, d)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), [args(call)[2]]) }
  end

  def test_remove_list_elements_at_the_start
    source = "f(a, b, c, d)\n"
    assert_equal "f(c, d)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), args(call)[0..1]) }
  end

  def test_remove_list_elements_at_the_end
    source = "f(a, b, c, d)\n"
    assert_equal "f(a, b)\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), args(call)[2..3]) }
  end

  def test_remove_list_elements_apart_from_each_other
    source = "f(a, b, c, d, e)\n"
    assert_equal "f(b, d)\n", edit_call(source) { |e, call|
      e.remove_list_elements(args(call), args(call).values_at(0, 2, 4))
    }
    assert_equal "f(a, c, e)\n", edit_call(source) { |e, call|
      e.remove_list_elements(args(call), args(call).values_at(1, 3))
    }
  end

  def test_remove_list_elements_records_one_edit_per_run
    doc = Document.new("f(a, b, c, d, e)\n")
    call = doc.ast.statements.body.first
    set = doc.edit_set
    set.remove_list_elements(args(call), args(call).values_at(0, 1, 3))
    assert_equal 2, set.edits.size
  end

  def test_remove_list_elements_all_of_them
    source = "f(a, b, c)\n"
    assert_equal "f()\n", edit_call(source) { |e, call| e.remove_list_elements(args(call), args(call)) }
  end

  def test_remove_list_elements_all_of_them_takes_the_trailing_comma
    assert_equal "f()\n", edit_call("f(a, b,)\n") { |e, call| e.remove_list_elements(args(call), args(call)) }

    doc = Document.new("[a, b ,]\n")
    els = doc.ast.statements.body.first.elements
    assert_equal("[]\n", doc.rewrite { |e| e.remove_list_elements(els, els) })

    doc = Document.new("{ a: 1, b: 2, }\n")
    els = doc.ast.statements.body.first.elements
    assert_equal("{  }\n", doc.rewrite { |e| e.remove_list_elements(els, els) })

    doc = Document.new("[\n  a,\n  b,\n]\n")
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  \n]\n", doc.rewrite { |e| e.remove_list_elements(els, els) })
  end

  def test_remove_list_elements_with_none_records_nothing
    doc = Document.new("f(a,b)\n")
    call = doc.ast.statements.body.first
    set = doc.edit_set
    set.remove_list_elements(args(call), [])
    assert_predicate set, :empty?
  end

  def test_remove_list_elements_ignores_order_and_duplicates
    source = "f(a, b, c, d)\n"
    assert_equal "f(a, d)\n", edit_call(source) { |e, call|
      e.remove_list_elements(args(call), args(call).values_at(2, 1, 2))
    }
  end

  def test_remove_list_elements_keeps_the_formatting_of_the_rest
    source = <<~RUBY
      [
        a, # first
        b,
        c,
        d, # last
      ]
    RUBY
    doc = Document.new(source)
    els = doc.ast.statements.body.first.elements
    assert_equal("[\n  a, # first\n  d, # last\n]\n", doc.rewrite { |e| e.remove_list_elements(els, els[1..2]) })
    assert_equal("[\n  c,\n  d, # last\n]\n", doc.rewrite { |e| e.remove_list_elements(els, els[0..1]) })
  end

  def test_remove_list_elements_rejects_an_element_from_elsewhere
    doc = Document.new("f(a, b)\ng(c)\n")
    f, g = doc.ast.statements.body
    set = doc.edit_set
    error = assert_raises(ArgumentError) { set.remove_list_elements(args(f), [args(f).first, args(g).first]) }
    assert_match(/not in the list/, error.message)
    assert_predicate set, :empty?
  end

  def test_remove_list_elements_edits_do_not_overlap_each_other
    random = Random.new(7)
    200.times do
      count = random.rand(1..7)
      names = ("a".."g").first(count)
      source = "f(#{names.join(", ")})\n"
      doc = Document.new(source)
      call = doc.ast.statements.body.first
      chosen = args(call).select { random.rand < 0.5 }
      kept = names - chosen.map(&:slice)
      set = doc.edit_set
      set.remove_list_elements(args(call), chosen)
      set.edits.combination(2).each { |x, y| refute x.overlaps?(y), "#{source} removing #{chosen.map(&:slice)}" }
      out, = Rewriter.apply(source, [set])
      assert_equal "f(#{kept.join(", ")})\n", out
      assert_predicate Document.new(out), :valid?
    end
  end

  private

  def edited(source)
    set = EditSet.new(source)
    yield set
    Rewriter.apply(source, [set]).first
  end

  def recorded(source)
    set = EditSet.new(source)
    yield set
    set.edits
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
