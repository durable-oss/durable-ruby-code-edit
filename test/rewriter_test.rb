# frozen_string_literal: true

class RewriterTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_overlapping_sets_are_skipped_whole
    first = set("abcdef") { |e| e.replace(0...3, "X") }
    second = set("abcdef") do |e|
      e.replace(2...4, "Y")
      e.replace(5...6, "Z")
    end
    out, applied = Rewriter.apply("abcdef", [second, first])
    assert_equal "Xdef", out
    assert_equal [first], applied
  end

  def test_inserts_at_the_same_point_conflict_and_the_first_set_given_wins
    first = set("ab") { |e| e.insert_before(1...1, "1") }
    second = set("ab") { |e| e.insert_before(1...1, "2") }
    assert_equal ["a1b", [first]], Rewriter.apply("ab", [first, second])
    assert_equal ["a2b", [second]], Rewriter.apply("ab", [second, first])
  end

  def test_sets_starting_at_the_same_offset_are_taken_in_the_order_given
    sets = Array.new(10) { |i| set("abc") { |e| e.replace(0...2, i.to_s) } }
    assert_equal ["0c", [sets[0]]], Rewriter.apply("abc", sets)
    assert_equal ["9c", [sets[9]]], Rewriter.apply("abc", sets.reverse)
  end

  def test_empty_sets_apply_trivially
    empty = EditSet.new("abc")
    out, applied = Rewriter.apply("abc", [empty])
    assert_equal "abc", out
    assert_equal [empty], applied
  end

  def test_empty_sets_never_conflict
    edit = set("abc") { |e| e.replace(0...3, "X") }
    empty = EditSet.new("abc")
    out, applied = Rewriter.apply("abc", [edit, empty])
    assert_equal "X", out
    assert_equal 2, applied.size
  end

  def test_no_sets_leaves_the_source_alone
    assert_equal ["abc", []], Rewriter.apply("abc", [])
  end

  def test_applied_sets_are_listed_in_offset_order
    late = set("abcdef") { |e| e.replace(4...5, "E") }
    early = set("abcdef") { |e| e.replace(0...1, "A") }
    middle = set("abcdef") { |e| e.replace(2...3, "C") }
    out, applied = Rewriter.apply("abcdef", [late, early, middle])
    assert_equal "AbCdEf", out
    assert_equal [early, middle, late], applied
  end

  def test_a_set_is_ordered_by_its_earliest_edit_not_its_first_recorded
    wide = set("abcdef") do |e|
      e.replace(5...6, "F")
      e.replace(0...1, "A")
    end
    narrow = set("abcdef") { |e| e.replace(1...2, "B") }
    _, applied = Rewriter.apply("abcdef", [narrow, wide])
    assert_equal [wide, narrow], applied
  end

  def test_adjacent_sets_both_apply
    left = set("abcd") { |e| e.replace(0...2, "X") }
    right = set("abcd") { |e| e.replace(2...4, "Y") }
    assert_equal ["XY", [left, right]], Rewriter.apply("abcd", [right, left])
  end

  def test_an_insert_at_the_end_of_another_sets_replacement_applies
    replace = set("abc") { |e| e.replace(0...2, "X") }
    insert = set("abc") { |e| e.insert_after(0...2, "!") }
    assert_equal "X!c", Rewriter.apply("abc", [replace, insert]).first
  end

  def test_an_insert_at_the_start_of_another_sets_replacement_conflicts
    replace = set("abc") { |e| e.replace(1...3, "X") }
    insert = set("abc") { |e| e.insert_before(1...3, "!") }
    out, applied = Rewriter.apply("abc", [replace, insert])
    assert_equal "aX", out
    assert_equal [replace], applied
  end

  def test_a_skipped_set_does_not_block_later_sets
    first = set("abcdef") { |e| e.replace(0...2, "X") }
    skipped = set("abcdef") { |e| e.replace(1...4, "Y") }
    later = set("abcdef") { |e| e.replace(3...5, "Z") }
    out, applied = Rewriter.apply("abcdef", [first, skipped, later])
    assert_equal "XcZf", out
    assert_equal [first, later], applied
  end

  def test_a_set_is_checked_against_every_set_accepted_before_it
    a = set("abcdef") { |e| e.replace(0...1, "A") }
    c = set("abcdef") { |e| e.replace(2...3, "C") }
    clashes_with_c = set("abcdef") do |e|
      e.replace(4...5, "E")
      e.replace(2...3, "!")
    end
    out, applied = Rewriter.apply("abcdef", [a, c, clashes_with_c])
    assert_equal "AbCdef", out
    assert_equal [a, c], applied
  end

  def test_edits_in_one_set_may_be_recorded_in_any_order
    edits = set("abcdef") do |e|
      e.replace(4...5, "E")
      e.replace(0...1, "A")
      e.replace(2...3, "C")
    end
    assert_equal "AbCdEf", Rewriter.apply("abcdef", [edits]).first
  end

  def test_inserts_at_one_point_keep_the_order_they_were_recorded_in
    edits = set("ab") do |e|
      e.insert_after(0...1, "X")
      e.insert_before(1...2, "Y")
      e.insert_before(1...1, "Z")
    end
    assert_equal "aXYZb", Rewriter.apply("ab", [edits]).first

    many = set("ab") { |e| 30.times { |i| e.insert_before(1...1, "#{i}.") } }
    assert_equal "a#{(0...30).map { |i| "#{i}." }.join}b", Rewriter.apply("ab", [many]).first
  end

  def test_inserts_go_before_a_replacement_at_the_same_point
    edits = set("abc") do |e|
      e.replace(1...2, "B")
      e.insert_before(1...2, "<")
      e.insert_before(1...2, "[")
    end
    assert_equal "a<[Bc", Rewriter.apply("abc", [edits]).first
  end

  def test_insert_before_and_after_wrap_a_replacement
    edits = set("abc") do |e|
      e.insert_after(1...2, ">")
      e.replace(1...2, "B")
      e.insert_before(1...2, "<")
    end
    assert_equal "a<B>c", Rewriter.apply("abc", [edits]).first
  end

  def test_edits_at_the_ends_of_the_source
    edits = set("abc") do |e|
      e.insert_before(0...0, "^")
      e.insert_after(3...3, "$")
    end
    assert_equal "^abc$", Rewriter.apply("abc", [edits]).first
  end

  def test_replacing_the_whole_source
    assert_equal "xyz", Rewriter.apply("abc", [set("abc") { |e| e.replace(0...3, "xyz") }]).first
  end

  def test_inserting_into_an_empty_source
    assert_equal "x", Rewriter.apply("", [set("") { |e| e.insert_before(0...0, "x") }]).first
  end

  def test_replacement_text_may_be_longer_or_shorter
    edits = set("a-b-c") do |e|
      e.replace(1...2, " plus ")
      e.replace(3...4, "")
    end
    assert_equal "a plus bc", Rewriter.apply("a-b-c", [edits]).first
  end

  def test_the_source_is_not_modified
    source = +"abc"
    out, = Rewriter.apply(source, [set(source) { |e| e.replace(0...1, "X") }])
    assert_equal "abc", source
    assert_equal "Xbc", out
    refute_same source, out
  end

  def test_a_frozen_source_gives_an_unfrozen_result
    source = "abc"
    out, = Rewriter.apply(source, [set(source) { |e| e.replace(0...1, "X") }])
    refute_predicate out, :frozen?
  end

  def test_multibyte_source_is_edited_by_byte_offset
    source = "# ünïcödé\nhéllo.deliver\n"
    doc = Document.new(source)
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :deliver }
    out = doc.rewrite { |e| e.replace(call.message_loc, "deliver_now") }
    assert_equal "# ünïcödé\nhéllo.deliver_now\n", out
    assert_equal Encoding::UTF_8, out.encoding
  end

  def test_multibyte_replacement_text
    out, = Rewriter.apply("a.b", [set("a.b") { |e| e.replace(0...1, "ünï") }])
    assert_equal "ünï.b", out
    assert_predicate out, :valid_encoding?
  end

  def test_the_result_keeps_the_source_encoding
    out, = Rewriter.apply("abc".b, [set("abc") { |e| e.replace(0...1, "X") }])
    assert_equal Encoding::BINARY, out.encoding
    assert_equal "Xbc".b, out
  end

  def test_text_the_source_encoding_cannot_hold_is_an_error
    source = "ab".encode(Encoding::US_ASCII)
    edits = set(source) { |e| e.replace(0...1, "é") }
    error = assert_raises(Encoding::CompatibilityError) { Rewriter.apply(source, [edits]) }
    assert_match(/US-ASCII/, error.message)
    assert_equal "ab", source
  end

  def test_ascii_text_in_a_us_ascii_source_is_fine
    source = "ab".encode(Encoding::US_ASCII)
    out, = Rewriter.apply(source, [set(source) { |e| e.replace(0...1, "X") }])
    assert_equal "Xb", out
    assert_equal Encoding::US_ASCII, out.encoding
  end

  def test_text_in_another_encoding_that_is_invalid_utf8_is_an_error
    latin1 = "é".encode(Encoding::ISO_8859_1)
    edits = set("ab") { |e| e.replace(0...1, latin1) }
    assert_raises(Encoding::CompatibilityError) { Rewriter.apply("ab", [edits]) }
  end

  def test_invalid_bytes_in_the_text_are_an_error
    edits = set("ab") { |e| e.insert_before(1...1, "\xFF".b) }
    assert_raises(Encoding::CompatibilityError) { Rewriter.apply("ab", [edits]) }
  end

  def test_an_edit_that_splits_a_multibyte_character_is_an_error
    edits = set("é") { |e| e.replace(0...1, "x") }
    assert_raises(Encoding::CompatibilityError) { Rewriter.apply("é", [edits]) }
  end

  def test_a_source_that_was_already_invalid_is_not_an_error
    source = "a\xFFb".dup.force_encoding(Encoding::UTF_8)
    out, = Rewriter.apply(source, [set(source) { |e| e.replace(0...1, "X") }])
    assert_equal "X\xFFb".b, out.b
    refute_predicate out, :valid_encoding?
  end

  def test_a_binary_source_takes_any_bytes
    out, = Rewriter.apply("ab".b, [set("ab") { |e| e.replace(0...1, "é\xFF".b) }])
    assert_equal "é\xFFb".b, out
  end

  def test_document_rewrite_raises_the_encoding_error_too
    doc = Document.new("a = 1\n".encode(Encoding::US_ASCII))
    assert_raises(Encoding::CompatibilityError) { doc.rewrite { |e| e.replace(0...1, "ü") } }
  end

  def test_any_object_with_edits_is_a_set
    duck = Struct.new(:edits).new([Edit.new(0, 1, "X")])
    assert_equal ["Xbc", [duck]], Rewriter.apply("abc", [duck])
  end

  # Random edit sets checked against a slow reference: greedy acceptance in
  # order of each set's first offset, then the source rebuilt left to right.
  # Offsets are random bytes, so some edits split the two-byte "é"; those
  # must raise.
  def test_random_sets_match_a_reference
    random = Random.new(42)
    raised = clean = 0
    400.times do
      source = Array.new(random.rand(0..12)) { %w[a b c é].sample(random: random) }.join
      size = source.bytesize
      sets = Array.new(random.rand(0..5)) do
        edits = EditSet.new(source)
        random.rand(0..3).times do
          first = random.rand(0..size)
          last = random.rand < 0.3 ? first : random.rand(first..size)
          # Edits inside one set must not overlap; Rewriter does not check that.
          next if edits.edits.any? { |e| reference_conflict?(e, Edit.new(first, last, "")) }

          edits.replace(first...last, %w[X YY Z].sample(random: random) * random.rand(0..2))
        end
        edits
      end
      expected_bytes, expected_applied = reference_apply(source, sets)
      context = "source #{source.inspect}, sets #{sets.map(&:edits).inspect}"
      if expected_bytes.dup.force_encoding(Encoding::UTF_8).valid_encoding?
        out, applied = Rewriter.apply(source, sets)
        assert_equal [expected_bytes, expected_applied], [out.b, applied], context
        clean += 1
      else
        assert_raises(Encoding::CompatibilityError, context) { Rewriter.apply(source, sets) }
        raised += 1
      end
    end
    assert_operator raised, :>, 20
    assert_operator clean, :>, 200
  end

  private

  def set(source)
    edits = EditSet.new(source)
    yield edits
    edits
  end

  # Kept deliberately unlike the implementation: overlap is decided on the
  # bytes each edit covers, and the output is built front to back.
  def reference_apply(source, sets)
    ordered = sets.each_with_index.sort_by { |s, i| [s.edits.map(&:start_offset).min || 0, i] }.map(&:first)
    accepted = []
    applied = []
    ordered.each do |s|
      next if s.edits.any? { |e| accepted.any? { |a| reference_conflict?(a, e) } }

      accepted.concat(s.edits)
      applied << s
    end

    bytes = source.b
    out = "".b
    pos = 0
    accepted.each_with_index.sort_by { |e, i| [e.start_offset, e.end_offset > e.start_offset ? 1 : 0, i] }
            .each do |e, _|
      out << bytes.byteslice(pos...e.start_offset) << e.text.b
      pos = e.end_offset
    end
    out << bytes.byteslice(pos..)
    [out, applied]
  end

  def reference_conflict?(a, b)
    return true if a.start_offset == b.start_offset

    covered = ->(e) { (e.start_offset...e.end_offset).to_a }
    point_inside = lambda do |point, e|
      point.start_offset == point.end_offset && e.start_offset < point.start_offset && point.start_offset < e.end_offset
    end
    covered.call(a).intersect?(covered.call(b)) || point_inside.call(a, b) || point_inside.call(b, a)
  end
end
