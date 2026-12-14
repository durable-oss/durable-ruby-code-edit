# frozen_string_literal: true

module DurableRubyCodeEdit
  # Questions code that edits Ruby asks about Prism nodes: a call's
  # arguments, a hash's pairs, a constant's name, a receiver chain.
  #
  # Call them on the module (+NodeQueries.arguments(node)+), or include it
  # to get them as private methods.
  module NodeQueries
    module_function

    # @param node [Prism::CallNode]
    # @return [Array<Prism::Node>] positional and keyword arguments, in source order
    def arguments(node)
      node.arguments&.arguments || []
    end

    # @param node [Prism::CallNode]
    # @return [Prism::KeywordHashNode, nil] the trailing keyword hash
    #   (+foo(a, b: 1)+), if any
    def keyword_hash(node)
      last = arguments(node).last
      last if last.is_a?(Prism::KeywordHashNode)
    end

    # @param node [Prism::CallNode]
    # @return [Array<Prism::Node>] arguments that are not part of the trailing keyword hash
    def positional_arguments(node)
      args = arguments(node)
      args.last.is_a?(Prism::KeywordHashNode) ? args[0..-2] : args
    end

    # @param assoc [Prism::Node]
    # @return [String, nil] the symbol or string key of a hash pair
    def key_name(assoc)
      return unless assoc.is_a?(Prism::AssocNode)

      key = assoc.key
      key.unescaped if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
    end

    # @param hash [Prism::Node]
    # @return [Array<Prism::AssocNode>] pairs of a keyword hash or hash
    #   literal; empty for anything else
    def pairs(hash)
      return [] unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

      hash.elements.grep(Prism::AssocNode)
    end

    # @param hash [Prism::Node]
    # @param name [String, Symbol]
    # @return [Prism::AssocNode, nil] the pair whose key is +name+
    def find_pair(hash, name)
      name = name.to_s
      pairs(hash).find { |pair| key_name(pair) == name }
    end

    # @param node [Prism::CallNode]
    # @return [Prism::KeywordHashNode, Prism::HashNode, nil] the last
    #   argument when it is an options hash, braced or not
    def options_hash(node)
      last = arguments(node).last
      last if last.is_a?(Prism::KeywordHashNode) || last.is_a?(Prism::HashNode)
    end

    # @param node [Prism::Node]
    # @param name [String, Symbol, nil]
    # @return [Boolean] whether +node+ is a symbol literal (named +name+, when given)
    def symbol?(node, name = nil)
      node.is_a?(Prism::SymbolNode) && (name.nil? || node.unescaped == name.to_s)
    end

    # @param node [Prism::Node]
    # @return [String, nil] "ActiveRecord::Base" for a constant read or
    #   path; nil for anything else, or a path with a dynamic part
    def constant_name(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode then node.full_name.delete_prefix("::")
      end
    rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
      nil
    end

    # Names along a receiver chain, outermost last:
    # +Rails.application.config.x = 1+ gives ["Rails", "application", "config", "x="].
    #
    # @param node [Prism::Node]
    # @return [Array<String>]
    def call_chain(node)
      names = []
      current = node
      while current.is_a?(Prism::CallNode)
        names.unshift(current.name.to_s)
        current = current.receiver
      end
      name = constant_name(current)
      names.unshift(name) if name
      names
    end

    # Where the heredoc bodies a node opens end. A heredoc's body sits on the
    # lines after the node, outside its location, so deleting a statement by
    # its location alone leaves the body behind as code.
    #
    # @param node [Prism::Node]
    # @return [Integer, nil] the byte offset just past the last heredoc
    #   terminator in +node+, or nil when it opens no heredoc
    def heredoc_end(node)
      ends = []
      stack = [node]
      until stack.empty?
        current = stack.pop
        heredoc = current.respond_to?(:heredoc?) && current.heredoc? && current.closing_loc
        ends << current.closing_loc.end_offset if heredoc
        stack.concat(current.compact_child_nodes)
      end
      ends.max
    end

    # The bytes from the start of a call's message to the end of its
    # arguments: what to replace when rewriting +recv.foo(a)+ to +recv.bar(b)+.
    # A block argument (+&blk+) counts as an argument; a literal block does
    # not. For +recv.(a)+, which has no message, the range starts at the
    # opening parenthesis.
    #
    # @param node [Prism::CallNode]
    # @return [Range] a byte range
    def message_through_arguments(node)
      first = node.message_loc || node.opening_loc
      block_argument = node.block if node.block.is_a?(Prism::BlockArgumentNode)
      ends = [first, node.closing_loc, node.arguments&.location, block_argument&.location].compact.map(&:end_offset)
      first.start_offset...ends.max
    end
  end
end
