# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"
require "set"
require_relative "closed_world"
require_relative "literal"

module Sigfactory
  # What a block that code keeps and runs later by `call` can do to the object
  # around it: the instance variables that some block of the texts writes, and
  # the methods that one calls on self. A block runs on the self it was written
  # with, so `fetcher.call(page)` on a local writes no variable that no block
  # writes. A block straight in the body of a class has the class as self, and
  # what runs it on an object, as a callback does, is a library and no `call`.
  # A method object runs the method whose name it was asked for. Pure: it knows
  # Prism and nothing of the checker, Rails, or files.
  class HeldBlocks
    # @rbs @texts: Array[String]
    # @rbs @written: Set[Symbol]
    # @rbs @called: Set[Symbol]
    # @rbs @open: bool

    # @rbs texts: Array[String]
    #: (Array[String]) -> void
    def initialize(texts)
      @texts = texts
      @written = Set.new
      @called = Set.new
      @open = false
    end

    # Whether a block may write the variable. The caller says whether a call of
    # a method on self can.
    # @rbs name: Symbol
    #: (Symbol) { (Symbol) -> bool } -> bool
    def write?(name)
      read
      @open || @written.include?(name) || @called.any? { yield _1 }
    end

    private

    #: () -> void
    def read
      texts = @texts
      @texts = []
      texts.each do |text|
        result = Trees.of(text)
        # What does not parse is no Ruby, such as a shell script.
        next unless result.success?

        nodes = [[result.value, false, false]] #: Array[[Prism::Node, bool, bool]]
        while (node, body, held = nodes.pop)
          inner = held
          case node
          # A def in a block writes on the object that it runs on, as any does.
          when Prism::DefNode then body = true
          when Prism::BlockNode, Prism::LambdaNode
            inner = true if body
            body = true
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
            @written << node.name if held
          when Prism::SuperNode, Prism::ForwardingSuperNode then @open = true if held
          when Prism::CallNode then call(node, held)
          when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
            @called << :"#{node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name}" if held && node.receiver.is_a?(Prism::SelfNode)
          end
          node.compact_child_nodes.each { nodes << [_1, body, inner] }
        end
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs held: bool
    #: (Prism::CallNode, bool) -> void
    def call(node, held)
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      objects = ClosedWorld::METHOD_OBJECTS.include?(node.name)
      return unless objects || (held && own)

      if objects || ClosedWorld::SENDS.include?(node.name)
        first = node.arguments&.arguments&.first
        if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) then @called << Literal.symbol(first.unescaped)
        elsif first || !objects then @open = true
        end
      elsif ClosedWorld::STRING_EVALS.include?(node.name) && node.arguments || %i[instance_variable_set remove_instance_variable binding].include?(node.name) || node.block.is_a?(Prism::BlockArgumentNode) && ClosedWorld::BODIES.include?(node.name)
        @open = true
      else @called << node.name
      end
    end
  end
end
