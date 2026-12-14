# frozen_string_literal: true

module DurableRubyCodeEdit
  # A Ruby file or ERB template parsed with Prism. For a template, Prism
  # parses the embedded Ruby ({Erb.to_ruby}), whose byte offsets match the
  # template's, so edits built from the tree apply to the template itself.
  class Document
    # @return [String] path on disk, or a label for in-memory source
    attr_reader :path
    # @return [String] the file's contents
    attr_reader :source
    # @return [String] what Prism parsed: +source+ itself, or for ERB the
    #   embedded Ruby at the same offsets
    attr_reader :ruby_source
    # @return [Prism::ParseResult]
    attr_reader :result

    # @param source [String]
    # @param path [String] also decides whether the source is ERB ({#erb?})
    def initialize(source, path: "(string)")
      @source = source
      @path = path
      @ruby_source = erb? ? Erb.to_ruby(source) : source
      @result = parse
      @lines = source.lines
    end

    # @return [Boolean] whether the source is an ERB template. Subclasses
    #   can widen this (Rails runs fixture YAML through ERB, for example).
    def erb?
      path.end_with?(".erb")
    end

    # @return [Boolean] whether the source is a view template (ERB or
    #   Builder), compiled into a method body, where +yield+ is legal
    def template?
      erb? || path.end_with?(".builder")
    end

    # @return [Boolean] whether Prism parsed the source without errors
    def valid?
      errors.empty?
    end

    # Parse errors, ignoring +yield+ at the top level of a template.
    # @return [Array<Prism::ParseError>]
    def errors
      template? ? result.errors.reject { |e| e.type == :invalid_yield } : result.errors
    end

    # @return [Prism::ProgramNode]
    def ast
      result.value
    end

    # @param number [Integer] 1-based line number
    # @return [String] the line without its newline; empty past the end
    #   of the source or for a number below 1
    def line(number)
      return "" unless number.positive?

      (@lines[number - 1] || "").chomp
    end

    # Yields every node in the tree, depth first, in source order.
    #
    # @yieldparam node [Prism::Node]
    # @return [Enumerator, void] an Enumerator when no block is given
    def each_node
      return enum_for(:each_node) unless block_given?

      stack = [ast]
      until stack.empty?
        node = stack.pop
        yield node
        stack.concat(node.compact_child_nodes.reverse)
      end
    end

    # @return [EditSet] an empty edit set for this document's offsets
    def edit_set
      EditSet.new(ruby_source)
    end

    # Builds one {EditSet}, applies it, and returns the edited source. The
    # document itself is unchanged; parse the result again to keep editing.
    #
    # @yieldparam edits [EditSet]
    # @return [String]
    def rewrite
      edits = edit_set
      yield edits
      Rewriter.apply(source, [edits]).first
    end

    private

    # Templates are scripts in a method body: +yield+ is legal there.
    # Prism versions before partial_script raise ArgumentError for it.
    def parse
      return Prism.parse(@ruby_source, filepath: path) unless template?

      Prism.parse(@ruby_source, filepath: path, partial_script: true)
    rescue ArgumentError
      Prism.parse(@ruby_source, filepath: path)
    end
  end
end
