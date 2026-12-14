# frozen_string_literal: true

class EditTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_fields
    edit = Edit.new(1, 3, "x")
    assert_equal 1, edit.start_offset
    assert_equal 3, edit.end_offset
    assert_equal "x", edit.text
    assert_equal Edit.new(1, 3, "x"), edit
  end

  def test_disjoint_replacements_do_not_overlap
    refute_overlap Edit.new(0, 2, ""), Edit.new(3, 5, "")
  end

  def test_adjacent_replacements_do_not_overlap
    refute_overlap Edit.new(0, 2, ""), Edit.new(2, 4, "")
  end

  def test_replacements_sharing_bytes_overlap
    assert_overlap Edit.new(0, 3, ""), Edit.new(2, 5, "")
  end

  def test_a_replacement_inside_another_overlaps
    assert_overlap Edit.new(0, 10, ""), Edit.new(3, 4, "")
  end

  def test_identical_replacements_overlap
    assert_overlap Edit.new(2, 4, "a"), Edit.new(2, 4, "b")
  end

  def test_replacements_with_the_same_start_overlap
    assert_overlap Edit.new(2, 3, ""), Edit.new(2, 8, "")
  end

  def test_inserts_at_the_same_point_overlap
    assert_overlap Edit.new(4, 4, "a"), Edit.new(4, 4, "b")
  end

  def test_inserts_at_different_points_do_not_overlap
    refute_overlap Edit.new(4, 4, "a"), Edit.new(5, 5, "b")
  end

  def test_an_insert_strictly_inside_a_replacement_overlaps
    assert_overlap Edit.new(0, 4, ""), Edit.new(2, 2, "x")
  end

  def test_an_insert_at_the_start_of_a_replacement_overlaps
    assert_overlap Edit.new(2, 4, ""), Edit.new(2, 2, "x")
  end

  def test_an_insert_at_the_end_of_a_replacement_does_not_overlap
    refute_overlap Edit.new(2, 4, ""), Edit.new(4, 4, "x")
  end

  def test_an_insert_before_a_replacement_does_not_overlap
    refute_overlap Edit.new(2, 4, ""), Edit.new(1, 1, "x")
  end

  def test_overlaps_agrees_with_shared_bytes_for_every_small_pair
    spans = (0..4).flat_map { |s| (s..4).map { |e| [s, e] } }
    spans.product(spans).each do |(s1, e1), (s2, e2)|
      a = Edit.new(s1, e1, "")
      b = Edit.new(s2, e2, "")
      shared = (s1...e1).to_a & (s2...e2).to_a
      inside = (s1 < s2 && s2 < e1 && s2 == e2) || (s2 < s1 && s1 < e2 && s1 == e1)
      expected = s1 == s2 || !shared.empty? || inside
      assert_equal expected, a.overlaps?(b), "#{[s1, e1]} vs #{[s2, e2]}"
      assert_equal a.overlaps?(b), b.overlaps?(a), "overlaps? is not symmetric for #{[s1, e1]} and #{[s2, e2]}"
    end
  end

  private

  def assert_overlap(a, b)
    assert a.overlaps?(b), "expected #{a.to_a} to overlap #{b.to_a}"
    assert b.overlaps?(a), "expected #{b.to_a} to overlap #{a.to_a}"
  end

  def refute_overlap(a, b)
    refute a.overlaps?(b), "expected #{a.to_a} not to overlap #{b.to_a}"
    refute b.overlaps?(a), "expected #{b.to_a} not to overlap #{a.to_a}"
  end
end
