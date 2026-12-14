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

  def test_inserts_at_the_same_point_conflict
    first = set("ab") { |e| e.insert_before(1...1, "1") }
    second = set("ab") { |e| e.insert_before(1...1, "2") }
    out, applied = Rewriter.apply("ab", [first, second])
    assert_equal 1, applied.size
    assert_includes %w[a1b a2b], out
  end

  def test_empty_sets_apply_trivially
    empty = EditSet.new("abc")
    out, applied = Rewriter.apply("abc", [empty])
    assert_equal "abc", out
    assert_equal [empty], applied
  end

  def test_multibyte_source_is_edited_by_byte_offset
    source = "# ünïcödé\nhéllo.deliver\n"
    doc = Document.new(source)
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :deliver }
    out = doc.rewrite { |e| e.replace(call.message_loc, "deliver_now") }
    assert_equal "# ünïcödé\nhéllo.deliver_now\n", out
    assert_equal Encoding::UTF_8, out.encoding
  end

  private

  def set(source)
    edits = EditSet.new(source)
    yield edits
    edits
  end
end
