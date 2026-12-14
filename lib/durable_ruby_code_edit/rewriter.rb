# frozen_string_literal: true

module DurableRubyCodeEdit
  # Applies edit sets to a source string.
  module Rewriter
    module_function

    # Applies every edit set that does not overlap one accepted before it,
    # taking sets in order of their first edit. A set that conflicts is
    # skipped whole; callers can reparse and try it again on the result.
    #
    # @param source [String]
    # @param edit_sets [Array<#edits>] usually {EditSet}s; anything whose
    #   +edits+ returns an Array of {Edit}
    # @return [Array(String, Array)] the new source and the sets applied
    def apply(source, edit_sets)
      accepted = []
      applied = []
      edit_sets.sort_by { |set| set.edits.map(&:start_offset).min || 0 }.each do |set|
        edits = set.edits
        next if edits.any? { |e| accepted.any? { |a| a.overlaps?(e) } }

        accepted.concat(edits)
        applied << set
      end

      buffer = source.b
      accepted.sort_by { |e| [-e.start_offset, -e.end_offset] }.each do |edit|
        buffer[edit.start_offset...edit.end_offset] = edit.text.b
      end
      [buffer.force_encoding(source.encoding), applied]
    end
  end
end
