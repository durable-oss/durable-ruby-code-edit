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
    # deletes only +target+. A node that opens heredocs takes their bodies too:
    # they sit on the lines after it, outside its location.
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
      return remove(target) unless before.strip.empty? && (after.strip.empty? || after.strip.start_with?("#"))

      @edits << Edit.new(line_start, [line_end, heredoc_end(target)].max, "")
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
    # @raise [ArgumentError] if +element+ is not in +siblings+
    def remove_list_element(siblings, element)
      remove_list_elements(siblings, [element])
    end

    # Removes several elements of one comma-separated list, with their
    # separators. Each run of adjacent elements goes in one edit, so the
    # edits do not overlap; the rest of the list keeps its formatting and
    # comments. Order and duplicates in +elements+ do not matter, and an
    # empty +elements+ records nothing.
    #
    # @param siblings [Array<Prism::Node>] the list, in source order
    # @param elements [Array<Prism::Node>] elements of +siblings+ to remove
    # @return [void]
    # @raise [ArgumentError] if an element is not in +siblings+
    def remove_list_elements(siblings, elements)
      indexes = elements.map do |element|
        siblings.index(element) or raise ArgumentError, "#{element.inspect} is not in the list"
      end
      runs(indexes.uniq.sort).each { |first, last| remove_run(siblings, first, last) }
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
      when Range then range_offsets(target)
      else raise ArgumentError, "cannot edit #{target.class}"
      end
    end

    def range_offsets(range)
      first = range.begin
      last = range.end
      unless first.is_a?(Integer) && last.is_a?(Integer)
        raise ArgumentError, "cannot edit #{range.inspect}: it needs integer ends"
      end

      [first, range.exclude_end? ? last : last + 1]
    end

    # Sorted indexes grouped into runs of consecutive ones, as [first, last] pairs.
    def runs(indexes)
      indexes.slice_when { |a, b| b != a + 1 }.map { |run| [run.first, run.last] }
    end

    # Removes siblings[first..last] with a separator: the one after the run,
    # so a comment on the line of the element before it stays, or when the
    # run ends the list, the one before it. A run that is the whole list also
    # takes a trailing comma (+f(a, b,)+), which would otherwise be left
    # alone as +f(,)+.
    def remove_run(siblings, first, last)
      if last < siblings.size - 1
        remove(siblings[first].location.start_offset...siblings[last + 1].location.start_offset)
      elsif first.positive?
        remove_final_run(siblings[first - 1], siblings[first], siblings[last])
      else
        remove(siblings[first].location.start_offset...trailing_comma_end(siblings[last].location.end_offset))
      end
    end

    # Removes a run that ends the list, after +previous+. When the run has
    # lines of its own, they go whole, and only the comma after +previous+
    # goes with them (none, if the list keeps a trailing comma), so a comment
    # on the line of +previous+ stays put. Taking everything from +previous+
    # to the end of the run deleted that comment and moved the run's own
    # comment onto +previous+'s line.
    def remove_final_run(previous, run_first, run_last)
      after_previous = previous.location.end_offset
      run_end = run_last.location.end_offset
      lines = own_lines(run_first.location.start_offset, run_end)
      return remove(after_previous...run_end) unless lines

      remove(lines)
      comma = trailing_comma_end(after_previous)
      remove(after_previous...comma) unless trailing_comma_end(run_end) > run_end || comma == after_previous
    end

    # The lines from +start+ to +finish+, through the last newline, when
    # nothing but whitespace, a comma, and a comment shares them; nil otherwise.
    def own_lines(start, finish)
      line_start = (@source.b.rindex("\n", start - 1) || -1) + 1
      rest = @source.b.byteslice(finish..)[/\A[^\n]*\n?/]
      return unless @source.b.byteslice(line_start...start).strip.empty? && rest.match?(/\A[ \t]*,?[ \t]*(#.*)?\n?\z/)

      line_start...(finish + rest.bytesize)
    end

    # Where the heredoc bodies +target+ opens end, or 0: only a node opens one.
    def heredoc_end(target) = (target.is_a?(Prism::Node) && NodeQueries.heredoc_end(target)) || 0

    # The offset just past a comma that follows +offset+ with only whitespace
    # between; +offset+ itself when there is none.
    def trailing_comma_end(offset)
      bytes = @source.b
      comma = offset
      comma += 1 while comma < bytes.bytesize && bytes.getbyte(comma).chr.match?(/\s/)
      bytes.getbyte(comma) == ",".ord ? comma + 1 : offset
    end
  end
end
