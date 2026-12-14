# frozen_string_literal: true

module DurableRubyCodeEdit
  # Applies edit sets to a source string.
  module Rewriter
    module_function

    # Applies every edit set that does not overlap one accepted before it,
    # taking sets in order of their first edit (in the order given, for sets
    # that start at the same offset). A set that conflicts is
    # skipped whole; callers can reparse and try it again on the result.
    # Several inserts at one offset land in the order they were recorded,
    # before any replacement that starts there.
    #
    # @param source [String]
    # @param edit_sets [Array<#edits>] usually {EditSet}s; anything whose
    #   +edits+ returns an Array of {Edit}
    # @return [Array(String, Array)] the new source and the sets applied
    # @raise [Encoding::CompatibilityError] if the source is valid in its
    #   encoding and the edits would make it invalid, such as "é" inserted
    #   into US-ASCII source
    def apply(source, edit_sets)
      accepted = []
      applied = []
      in_order(edit_sets).each do |set|
        edits = set.edits
        next if edits.any? { |e| accepted.any? { |a| a.overlaps?(e) } }

        accepted.concat(edits)
        applied << set
      end
      [splice(source, accepted), applied]
    end

    # Sets by their first offset; a stable sort, so ties keep the order given.
    def in_order(edit_sets)
      edit_sets.each_with_index.sort_by { |set, i| [set.edits.map(&:start_offset).min || 0, i] }.map(&:first)
    end

    # Applies non-overlapping edits back to front, so earlier offsets stay
    # valid. At one offset the replacement goes first, then inserts from last
    # recorded to first, which leaves the inserts in the order they were
    # recorded.
    def splice(source, edits)
      buffer = source.b
      edits.each_with_index.sort_by { |e, i| [-e.start_offset, -e.end_offset, -i] }.each do |edit, _index|
        buffer[edit.start_offset...edit.end_offset] = edit.text.b
      end
      result = buffer.force_encoding(source.encoding)
      check_encoding(source, result)
      result
    end

    # Edits are spliced in as bytes, so text that the source's encoding
    # cannot hold would come out as invalid bytes. A source that was invalid
    # already is left to the caller.
    def check_encoding(source, result)
      return if result.valid_encoding? || !source.valid_encoding?

      raise Encoding::CompatibilityError,
            "the edits leave bytes that are not valid #{source.encoding} in the source"
    end

    private_class_method :in_order, :splice, :check_encoding
  end
end
