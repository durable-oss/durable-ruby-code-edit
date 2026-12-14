# frozen_string_literal: true

module DurableRubyCodeEdit
  # Edits that belong together: {Rewriter.apply} applies all of them or none.
  # Targets are Prism nodes, Prism locations, or byte ranges into the source
  # the set was made for.
  class EditSet
    # @return [Array<Edit>]
    attr_reader :edits

    # @param source [String] the source the offsets refer to
    def initialize(source)
      @source = source
      @edits = []
    end

    # Replaces a node, location, or byte range with +text+.
    #
    # @param target [Prism::Node, Prism::Location, Range]
    # @param text [String]
    # @return [void]
    def replace(target, text)
      first, last = offsets(target)
      @edits << Edit.new(first, last, text.to_s)
    end

    # Deletes a node, location, or byte range.
    #
    # @param target [Prism::Node, Prism::Location, Range]
    # @return [void]
    def remove(target)
      replace(target, "")
    end

    # Inserts +text+ immediately before +target+.
    #
    # @param target [Prism::Node, Prism::Location, Range]
    # @param text [String]
    # @return [void]
    def insert_before(target, text)
      first, = offsets(target)
      @edits << Edit.new(first, first, text.to_s)
    end

    # Inserts +text+ immediately after +target+.
    #
    # @param target [Prism::Node, Prism::Location, Range]
    # @param text [String]
    # @return [void]
    def insert_after(target, text)
      _, last = offsets(target)
      @edits << Edit.new(last, last, text.to_s)
    end

    # Deletes the whole line(s) +target+ sits on, including the trailing newline,
    # when nothing but whitespace or a comment shares those lines. Otherwise
    # deletes only +target+.
    #
    # @param target [Prism::Node, Prism::Location, Range]
    # @return [void]
    def remove_lines(target)
      first, last = offsets(target)
      bytes = @source.b
      line_start = first.zero? ? 0 : (bytes.rindex("\n", first - 1) || -1) + 1
      newline = bytes.index("\n", last)
      line_end = newline ? newline + 1 : bytes.bytesize
      before = bytes.byteslice(line_start, first - line_start)
      after = bytes.byteslice(last, line_end - last)
      if before.strip.empty? && (after.strip.empty? || after.strip.start_with?("#"))
        @edits << Edit.new(line_start, line_end, "")
      else
        remove(target)
      end
    end

    # Renames a symbol or string hash key, keeping its style (+key:+,
    # +:key =>+, +"key":+, +"key" =>+): only the name inside changes.
    #
    # @param assoc [Prism::AssocNode] a pair whose key is a symbol or string
    # @param new_name [String]
    # @return [void]
    def rename_key(assoc, new_name)
      key = assoc.key
      replace(key.is_a?(Prism::SymbolNode) ? key.value_loc : key.content_loc, new_name)
    end

    # Removes one element of a comma-separated list (arguments, hash pairs,
    # array elements) along with its separator.
    #
    # @param siblings [Array<Prism::Node>] the list, in source order
    # @param element [Prism::Node] one of +siblings+
    # @return [void]
    def remove_list_element(siblings, element)
      index = siblings.index(element)
      if index.positive?
        remove(siblings[index - 1].location.end_offset...element.location.end_offset)
      elsif siblings.size > 1
        remove(element.location.start_offset...siblings[1].location.start_offset)
      else
        remove(element)
      end
    end

    # Removes several elements of one comma-separated list. Removing
    # adjacent elements one at a time would produce overlapping edits, so
    # this rewrites the list as one edit.
    #
    # @param siblings [Array<Prism::Node>] the list, in source order
    # @param elements [Array<Prism::Node>] elements of +siblings+ to remove
    # @return [void]
    def remove_list_elements(siblings, elements)
      return remove_list_element(siblings, elements.first) if elements.size == 1

      kept = siblings - elements
      span = siblings.first.location.start_offset...siblings.last.location.end_offset
      replace(span, kept.map(&:slice).join(", "))
    end

    # @return [Boolean] whether no edits were recorded
    def empty?
      @edits.empty?
    end

    private

    def offsets(target)
      case target
      when Prism::Node then [target.location.start_offset, target.location.end_offset]
      when Prism::Location then [target.start_offset, target.end_offset]
      when Range then [target.begin, target.exclude_end? ? target.end : target.end + 1]
      else raise ArgumentError, "cannot edit #{target.class}"
      end
    end
  end
end
