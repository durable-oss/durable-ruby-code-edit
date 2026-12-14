# frozen_string_literal: true

class DiffTest < Minitest::Test
  include DurableRubyCodeEdit

  HEADER = "--- a/x.rb\n+++ b/x.rb\n"

  def test_diff
    diff = Diff.unified("a\nb\nc\n", "a\nB\nc\n", path: "x.rb")
    assert_equal "--- a/x.rb\n+++ b/x.rb\n@@ -1,3 +1,3 @@\n a\n-b\n+B\n c\n", diff
    assert_equal "", Diff.unified("same", "same", path: "x.rb")
  end

  def test_equal_texts_give_an_empty_diff
    assert_equal "", Diff.unified("", "", path: "x.rb")
    assert_equal "", Diff.unified("a\nb\n", "a\nb\n", path: "x.rb")
  end

  def test_the_path_names_both_sides
    diff = Diff.unified("a\n", "b\n", path: "app/models/user name.rb")
    assert diff.start_with?("--- a/app/models/user name.rb\n+++ b/app/models/user name.rb\n")
  end

  def test_context_is_three_lines
    assert_equal 3, Diff::CONTEXT
  end

  def test_diff_keeps_common_lines_inside_a_change
    diff = Diff.unified("a\nb\nc\nd\n", "a\nx\nc\ny\n", path: "x.rb")
    assert_equal "--- a/x.rb\n+++ b/x.rb\n@@ -1,4 +1,4 @@\n a\n-b\n+x\n c\n-d\n+y\n", diff
  end

  def test_diff_marks_a_missing_final_newline
    diff = Diff.unified("a\nb", "a\nc", path: "x.rb")
    assert_equal "--- a/x.rb\n+++ b/x.rb\n@@ -1,2 +1,2 @@\n a\n-b\n\\ No newline at end of file\n" \
                 "+c\n\\ No newline at end of file\n", diff
  end

  def test_adding_a_final_newline_changes_the_last_line
    diff = Diff.unified("a", "a\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,1 +1,1 @@\n-a\n\\ No newline at end of file\n+a\n", diff
  end

  def test_removing_a_final_newline_changes_the_last_line
    diff = Diff.unified("a\n", "a", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,1 +1,1 @@\n-a\n+a\n\\ No newline at end of file\n", diff
  end

  def test_an_unchanged_last_line_without_newline_is_marked_in_context
    diff = Diff.unified("a\nb", "x\nb", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,2 @@\n-a\n+x\n b\n\\ No newline at end of file\n", diff
  end

  def test_creating_a_file_starts_the_old_side_at_line_zero
    assert_equal "#{HEADER}@@ -0,0 +1,2 @@\n+a\n+b\n", Diff.unified("", "a\nb\n", path: "x.rb")
  end

  def test_emptying_a_file_starts_the_new_side_at_line_zero
    assert_equal "#{HEADER}@@ -1,2 +0,0 @@\n-a\n-b\n", Diff.unified("a\nb\n", "", path: "x.rb")
  end

  def test_pure_insertion
    diff = Diff.unified("a\nb\n", "a\nx\nb\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,3 @@\n a\n+x\n b\n", diff
  end

  def test_pure_deletion
    diff = Diff.unified("a\nx\nb\n", "a\nb\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,3 +1,2 @@\n a\n-x\n b\n", diff
  end

  def test_insertion_at_the_start
    diff = Diff.unified("a\nb\n", "x\na\nb\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,3 @@\n+x\n a\n b\n", diff
  end

  def test_insertion_at_the_end
    diff = Diff.unified("a\nb\n", "a\nb\nx\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,3 @@\n a\n b\n+x\n", diff
  end

  def test_context_stops_at_three_lines
    old_text = numbered(1..10)
    new_text = old_text.sub("5\n", "five\n")
    diff = Diff.unified(old_text, new_text, path: "x.rb")
    assert_equal "#{HEADER}@@ -2,7 +2,7 @@\n 2\n 3\n 4\n-5\n+five\n 6\n 7\n 8\n", diff
  end

  def test_context_is_cut_short_at_the_ends_of_the_file
    old_text = numbered(1..3)
    diff = Diff.unified(old_text, old_text.sub("2\n", "two\n"), path: "x.rb")
    assert_equal "#{HEADER}@@ -1,3 +1,3 @@\n 1\n-2\n+two\n 3\n", diff
  end

  def test_distant_changes_get_separate_hunks
    old_text = (1..20).map { |i| "#{i}\n" }.join
    new_text = old_text.sub("2\n", "two\n").sub("19\n", "nineteen\n")
    assert_equal 2, Diff.unified(old_text, new_text, path: "x.rb").scan(/^@@/).size
  end

  def test_changes_six_lines_apart_share_a_hunk
    old_text = numbered(1..9)
    new_text = old_text.sub("1\n", "X\n").sub("8\n", "Y\n")
    diff = Diff.unified(old_text, new_text, path: "x.rb")
    assert_equal "#{HEADER}@@ -1,9 +1,9 @@\n-1\n+X\n 2\n 3\n 4\n 5\n 6\n 7\n-8\n+Y\n 9\n", diff
  end

  def test_changes_seven_lines_apart_get_separate_hunks
    old_text = numbered(1..9)
    new_text = old_text.sub("1\n", "X\n").sub("9\n", "Y\n")
    diff = Diff.unified(old_text, new_text, path: "x.rb")
    assert_equal "#{HEADER}@@ -1,4 +1,4 @@\n-1\n+X\n 2\n 3\n 4\n@@ -6,4 +6,4 @@\n 6\n 7\n 8\n-9\n+Y\n", diff
  end

  def test_hunk_headers_count_lines_when_line_counts_change
    old_text = numbered(1..20)
    new_text = old_text.sub("3\n", "").sub("15\n", "15\nfifteen-and-a-half\nsixteen-ish\n")
    diff = Diff.unified(old_text, new_text, path: "x.rb")
    assert_equal ["@@ -1,6 +1,5 @@", "@@ -13,6 +12,8 @@"], diff.scan(/^@@.*@@$/)
  end

  def test_a_replaced_block_is_deletions_then_additions
    diff = Diff.unified("a\nb\nc\nd\n", "a\nx\ny\nd\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,4 +1,4 @@\n a\n-b\n-c\n+x\n+y\n d\n", diff
  end

  def test_crlf_lines_are_kept_byte_for_byte
    diff = Diff.unified("a\r\nb\r\n", "a\r\nc\r\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,2 @@\n a\r\n-b\r\n+c\r\n", diff
  end

  def test_multibyte_lines
    diff = Diff.unified("ünï\ncödé\n", "ünï\nCÖDÉ\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,2 +1,2 @@\n ünï\n-cödé\n+CÖDÉ\n", diff
    assert_predicate diff, :valid_encoding?
  end

  def test_a_line_that_only_moves_is_a_deletion_and_an_addition
    diff = Diff.unified("a\nb\nc\n", "b\nc\na\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,3 +1,3 @@\n-a\n b\n c\n+a\n", diff
  end

  def test_repeated_lines
    diff = Diff.unified("a\na\na\n", "a\na\n", path: "x.rb")
    assert_equal "#{HEADER}@@ -1,3 +1,2 @@\n a\n a\n-a\n", diff
  end

  def test_only_unified_is_public
    assert_equal [:unified], Diff.singleton_methods.sort
  end

  # Random texts, each pair checked by applying its diff to the old text,
  # and by the shape of the hunks: CONTEXT unchanged lines at either end of
  # a hunk unless the file ends there, and at least one line between hunks.
  def test_random_diffs_apply_back_to_the_new_text
    random = Random.new(20_261_214)
    600.times do
      old_text = random_text(random)
      new_text = random.rand < 0.2 ? random_text(random) : mutate(old_text, random)
      diff = Diff.unified(old_text, new_text, path: "x.rb")
      if old_text == new_text
        assert_equal "", diff
      else
        assert_equal new_text, apply_diff(old_text, diff), "diff did not apply:\n#{diff}"
      end
    end
  end

  private

  def numbered(range)
    range.map { |i| "#{i}\n" }.join
  end

  def random_text(random)
    lines = Array.new(random.rand(0..14)) { "#{%w[a b c d].sample(random: random)}\n" }
    lines[-1] = lines[-1].chomp if lines.any? && random.rand < 0.2
    lines.join
  end

  def mutate(text, random)
    lines = text.lines
    random.rand(1..3).times do
      at = random.rand(0..lines.size)
      case random.rand(3)
      when 0 then lines.insert(at, "#{%w[x y z].sample(random: random)}\n")
      when 1 then lines.delete_at(at)
      else lines[at] = "#{%w[x y z].sample(random: random)}\n" if at < lines.size
      end
    end
    lines.map { |line| line.end_with?("\n") ? line : "#{line}\n" }.join
  end

  # A strict applier for the subset of unified diff that Diff produces.
  def apply_diff(old_text, diff)
    old_lines = old_text.lines
    head, *hunks = diff.split(/^(?=@@ )/)
    assert_equal "--- a/x.rb\n+++ b/x.rb\n", head
    result = []
    pos = 0
    previous_end = nil
    hunks.each do |hunk|
      header, *body = hunk.lines
      match = header.match(/\A@@ -(\d+),(\d+) \+(\d+),(\d+) @@\n\z/)
      assert match, "bad hunk header #{header.inspect}"
      old_start, old_count, new_start, new_count = match.captures.map(&:to_i)
      lines = parse_body(body)

      assert_equal old_count, lines.count { |sign, _| sign != "+" }, header
      assert_equal new_count, lines.count { |sign, _| sign != "-" }, header
      assert_context_shape(lines, old_lines, old_start, old_count)

      at = old_count.zero? ? old_start : old_start - 1
      assert at >= pos, "hunks out of order or overlapping"
      # Full context on both sides plus a hidden line means the changes were
      # more than 2 * CONTEXT lines apart.
      assert at > previous_end, "touching hunks should have been merged:\n#{diff}" if previous_end
      result.concat(old_lines[pos...at])
      assert_equal (new_count.zero? ? new_start : new_start - 1), result.size, header
      pos = at
      lines.each do |sign, line|
        if sign == "+"
          result << line
        else
          assert_equal old_lines[pos], line, "context or deletion does not match the old text"
          result << line if sign == " "
          pos += 1
        end
      end
      previous_end = pos
    end
    result.concat(old_lines[pos..]).join
  end

  def parse_body(body)
    lines = []
    body.each do |raw|
      if raw == "\\ No newline at end of file\n"
        lines.last[1] = lines.last[1].chomp
      else
        assert_includes [" ", "-", "+"], raw[0]
        lines << [raw[0], raw[1..]]
      end
    end
    lines
  end

  def assert_context_shape(lines, old_lines, old_start, old_count)
    leading = lines.take_while { |sign, _| sign == " " }.size
    trailing = lines.reverse.take_while { |sign, _| sign == " " }.size
    assert_operator leading, :<=, Diff::CONTEXT
    assert_operator trailing, :<=, Diff::CONTEXT
    assert(leading == Diff::CONTEXT || old_start <= 1, "leading context cut short mid-file")
    hunk_end = old_count.zero? ? old_start : old_start - 1 + old_count
    assert(trailing == Diff::CONTEXT || hunk_end == old_lines.size, "trailing context cut short mid-file")
  end
end
