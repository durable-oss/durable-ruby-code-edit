# frozen_string_literal: true

module DurableRubyCodeEdit
  # A single replacement of the bytes in +start_offset...end_offset+ with +text+.
  # Offsets are byte offsets into the source, as Prism reports them.
  Edit = Struct.new(:start_offset, :end_offset, :text) do
    # @param other [Edit]
    # @return [Boolean] whether the two edits touch the same bytes or insert at the same point
    def overlaps?(other)
      return true if start_offset == other.start_offset

      start_offset < other.end_offset && other.start_offset < end_offset
    end
  end
end
