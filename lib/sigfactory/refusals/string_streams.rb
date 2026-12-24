# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The calls on `$stdout`, `$stderr`, and `$stdin` while a StringIO stands
  # there:
  #
  #     before, $stdout = $stdout, StringIO.new
  #     yield
  #     $stdout.string
  #
  # The checker keeps such a global at the class that Ruby starts with, IO,
  # whatever a line writes to it. `edits` writes a new StringIO in place of
  # each read that a call stands on, and the checker says what is left of its
  # refusals (LiteralShapes), so a misspelled call stays refused.
  #
  # The last statement in front of the read that writes the global has to be
  # the one that puts the StringIO there. A test whose own code writes none
  # finds what the setup of the file left.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class StringStreams
    CALLED = /\$std(?:out|err|in)\s*(?:=|,|&?\.)/ #: Regexp

    NAMES = %i[$stdout $stderr $stdin].freeze #: Array[Symbol]
    SETUPS = %i[setup before].freeze #: Array[Symbol]

    # The block that runs behind each test.
    ENDS = %i[teardown after].freeze #: Array[Symbol]

    # @rbs @program: Prism::Node

    # Each place is as FilteredLists gives it.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def self.edits(program) = new(program).edits

    # @rbs program: Prism::Node
    #: (Prism::Node) -> void
    def initialize(program)
      @program = program
    end

    #: () -> Array[FilteredLists::place]
    def edits
      ways(@program, []).filter_map do |way|
        read = way.last
        next unless read.is_a?(Prism::GlobalVariableReadNode) && NAMES.include?(read.name)

        call = way[-2]
        FilteredLists.over(read.location, "::StringIO.new") if call.is_a?(Prism::CallNode) && read.equal?(call.receiver) && string?(way, read.name)
      end
    end

    private

    # Each node, with the ones around it.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Array[Array[Prism::Node]]
    def ways(node, above)
      way = [*above, node]
      [way, *node.compact_child_nodes.flat_map { ways(_1, way) }]
    end

    # @rbs way: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Array[Prism::Node], Symbol) -> bool
    def string?(way, name)
      own = way.rindex { _1.is_a?(Prism::DefNode) } || -1
      way.each_cons(2).drop(own + 1).reverse_each do |around, inside|
        # What a `rescue` or an `ensure` finds may stand in front of the write.
        next unless around.is_a?(Prism::StatementsNode)

        write = around.body.take_while { !_1.equal?(inside) }.reverse.find { writes?(_1, name) && !hook?(_1, SETUPS + ENDS) }
        return puts?(write, name, way.fetch(own.negative? ? 0 : own)) if write
      end
      return false if way.any? { setup?(_1) }

      starts = ways(@program, []).map { _1.fetch(-1) }.select { setup?(_1) }
      starts.any? { |start| body(start).any? { puts?(_1, name, start) } }
    end

    # Whether the node is a method or a block that runs ahead of each test.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def setup?(node)
      return SETUPS.include?(node.name) if node.is_a?(Prism::DefNode)

      hook?(node, SETUPS)
    end

    # Whether the node hands a test's framework a block under one of the names.
    # @rbs node: Prism::Node
    # @rbs names: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> bool
    def hook?(node, names) = node.is_a?(Prism::CallNode) && node.receiver.nil? && names.include?(node.name) && node.block.is_a?(Prism::BlockNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def body(node)
      inner = case node
              when Prism::DefNode then node.body
              when Prism::CallNode then (block = node.block).is_a?(Prism::BlockNode) ? block.body : nil
              end
      inner.is_a?(Prism::StatementsNode) ? inner.body : []
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def writes?(node, name)
      return true if (node.is_a?(Prism::GlobalVariableWriteNode) || node.is_a?(Prism::GlobalVariableTargetNode)) && node.name == name

      node.compact_child_nodes.any? { writes?(_1, name) }
    end

    # Whether the statement itself puts a StringIO there.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs around: Prism::Node
    #: (Prism::Node, Symbol, Prism::Node) -> bool
    def puts?(node, name, around)
      case node
      when Prism::GlobalVariableWriteNode
        node.name == name ? new?(node.value, around) : puts?(node.value, name, around)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then puts?(node.value, name, around)
      when Prism::MultiWriteNode
        at = node.lefts.index { _1.is_a?(Prism::GlobalVariableTargetNode) && _1.name == name } or return false
        values = node.value
        values.is_a?(Prism::ArrayNode) && values.elements.size == node.lefts.size && new?(values.elements[at], around)
      else false
      end
    end

    # Whether the value is a new StringIO, or a local that holds nothing else.
    # @rbs node: Prism::Node?
    # @rbs around: Prism::Node
    #: (Prism::Node?, Prism::Node) -> bool
    def new?(node, around)
      case node
      when Prism::CallNode then node.name == :new && %w[StringIO ::StringIO].include?(node.receiver&.slice)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::GlobalVariableWriteNode then new?(node.value, around)
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
        written = ways(around, []).map { _1.fetch(-1) }.select { written?(_1, node.name) }
        written.any? && written.all? { (_1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::InstanceVariableWriteNode)) && !_1.value.equal?(node) && new?(_1.value, around) }
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def written?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        node.name == name
      else false
      end
    end
  end
end
