# frozen_string_literal: true

class DiffTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_diff
    diff = Diff.unified("a\nb\nc\n", "a\nB\nc\n", path: "x.rb")
    assert_equal "--- a/x.rb\n+++ b/x.rb\n@@ -1,3 +1,3 @@\n a\n-b\n+B\n c\n", diff
    assert_equal "", Diff.unified("same", "same", path: "x.rb")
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

  def test_distant_changes_get_separate_hunks
    old_text = (1..20).map { |i| "#{i}\n" }.join
    new_text = old_text.sub("2\n", "two\n").sub("19\n", "nineteen\n")
    assert_equal 2, Diff.unified(old_text, new_text, path: "x.rb").scan(/^@@/).size
  end
end
