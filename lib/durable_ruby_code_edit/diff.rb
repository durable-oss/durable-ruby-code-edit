# frozen_string_literal: true

module DurableRubyCodeEdit
  # Minimal unified diff, enough to preview edits without external tools.
  module Diff
    # Unchanged lines shown around each change.
    CONTEXT = 3

    module_function

    # @param old_text [String]
    # @param new_text [String]
    # @param path [String]
    # @return [String] a unified diff, empty when the texts are equal
    def unified(old_text, new_text, path:)
      return "" if old_text == new_text

      a = old_text.lines
      b = new_text.lines
      ops = operations(a, b)
      hunks = build_hunks(ops)
      out = "--- a/#{path}\n+++ b/#{path}\n"
      hunks.each { |hunk| out << render_hunk(hunk) }
      out
    end

    # Edit script as [op, old_index, new_index, line] with op in :eq, :del, :add.
    def operations(a, b)
      prefix = 0
      prefix += 1 while prefix < a.size && prefix < b.size && a[prefix] == b[prefix]
      suffix = 0
      suffix += 1 while suffix < a.size - prefix && suffix < b.size - prefix && a[-1 - suffix] == b[-1 - suffix]

      ops = (0...prefix).map { |i| [:eq, i, i, a[i]] }
      ops.concat(middle(a[prefix...(a.size - suffix)], b[prefix...(b.size - suffix)], prefix))
      (0...suffix).reverse_each do |k|
        i = a.size - 1 - k
        j = b.size - 1 - k
        ops << [:eq, i, j, a[i]]
      end
      ops
    end

    # Edit script for the differing middle of two texts, from their longest
    # common subsequence; indices are shifted by +offset+.
    def middle(a, b, offset)
      lengths = lcs_lengths(a, b)
      ops = []
      i = j = 0
      while i < a.size || j < b.size
        op = next_operation(a, b, i, j, lengths)
        ops << [op, offset + i, offset + j, op == :add ? b[j] : a[i]]
        i += 1 unless op == :add
        j += 1 unless op == :del
      end
      ops
    end

    # lengths[i][j] is the length of the longest common subsequence of a[i..] and b[j..].
    def lcs_lengths(a, b)
      lengths = Array.new(a.size + 1) { Array.new(b.size + 1, 0) }
      (a.size - 1).downto(0) do |i|
        (b.size - 1).downto(0) do |j|
          lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : [lengths[i + 1][j], lengths[i][j + 1]].max
        end
      end
      lengths
    end

    # The next step of the edit script at a[old_pos] and b[new_pos]: :eq, :del, or :add.
    def next_operation(a, b, old_pos, new_pos, lengths)
      old_left = old_pos < a.size
      new_left = new_pos < b.size
      if old_left && new_left && a[old_pos] == b[new_pos] then :eq
      elsif old_left && (!new_left || lengths[old_pos + 1][new_pos] >= lengths[old_pos][new_pos + 1]) then :del
      else :add
      end
    end

    # Groups changes into hunks. Two changes share a hunk when no more than
    # 2 * CONTEXT unchanged lines separate them, so their context would meet.
    def build_hunks(ops)
      changed = ops.each_index.reject { |k| ops[k][0] == :eq }
      groups = []
      changed.each do |k|
        if groups.last && k - groups.last.last - 1 <= CONTEXT * 2
          groups.last << k
        else
          groups << [k]
        end
      end
      groups.map do |group|
        first = [group.first - CONTEXT, 0].max
        last = [group.last + CONTEXT, ops.size - 1].min
        ops[first..last]
      end
    end

    # A side with no lines in the hunk names the line before it, as
    # diff -u does: "-0,0" for an empty old file.
    def render_hunk(hunk)
      old_count = hunk.count { |op| op[0] != :add }
      new_count = hunk.count { |op| op[0] != :del }
      old_start = hunk.first[1] + (old_count.zero? ? 0 : 1)
      new_start = hunk.first[2] + (new_count.zero? ? 0 : 1)
      out = "@@ -#{old_start},#{old_count} +#{new_start},#{new_count} @@\n"
      hunk.each do |op, _, _, line|
        sign = { eq: " ", del: "-", add: "+" }[op]
        out << sign << line
        out << "\n\\ No newline at end of file\n" unless line.end_with?("\n")
      end
      out
    end

    private_class_method :operations, :middle, :lcs_lengths, :next_operation, :build_hunks, :render_hunk
  end
end
