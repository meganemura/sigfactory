# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Says of each read of a tuple or a record in a def whether its elements
  # stay in their places there. The checker keeps the type of each place
  # whatever code the value reaches, and code can reach it by ways no list
  # ends: a pattern, the `===` of a case, the end of a block, a break. So this
  # lists where a value may stand, and it is let go anywhere else.
  #
  # It is pure: a def's tree in. It knows Prism and nothing of types, files,
  # or other defs.
  class Places
    # @rbs @back: Array[Symbol]
    # @rbs @drops: ^(Prism::CallNode) -> bool
    # @rbs @gives: Array[Symbol]
    # @rbs @reads: Array[Symbol]
    # @rbs @above: Hash[Prism::Node, Prism::Node]

    # The reads that give the receiver back under another type, whose places
    # the checker no longer follows.
    RETYPED = %i[to_a to_ary to_h to_hash].freeze #: Array[Symbol]

    # The calls on a collection that give no element of it.
    COUNTS = %i[size length count empty? any? all? none? one? include? member? key? has_key? value? has_value? index find_index
                hash nil? is_a? kind_of? instance_of? respond_to? class to_s inspect join == != ! eql? equal? <=> frozen? blank? present?
                sum pack].freeze #: Array[Symbol]

    # @rbs fn: Prism::DefNode
    # @rbs reads: Array[Symbol] -- the calls that leave each element in its place
    # @rbs back: Array[Symbol] -- the ones of them that may give back their receiver itself
    # @rbs gives: Array[Symbol] -- every call, one that changes it too, that may give back its receiver
    # @rbs drops: ^(Prism::CallNode) -> bool -- says of a call whether it takes no notice of what its block ends with
    #: (Prism::DefNode, Array[Symbol], Array[Symbol], Array[Symbol], ^(Prism::CallNode) -> bool) -> void
    def initialize(fn, reads, back, gives, drops)
      @drops = drops
      @gives = gives
      @reads = reads
      @back = back
      above = {} #: Hash[Prism::Node, Prism::Node]
      @above = above.compare_by_identity
      nodes = [fn] #: Array[Prism::Node]
      nodes.each do |node|
        inner = node.compact_child_nodes
        inner.each { @above[_1] = node }
        nodes.concat(inner)
      end
    end

    # Whether the value of a node, a read or a write of a variable, goes only
    # to a listed read, a multiple write, a test, a string, another variable,
    # or the end of the def.
    #: (Prism::Node) -> bool
    def kept?(node)
      retyped = false
      while (above = @above[node])
        case above
        when Prism::StatementsNode
          return true unless above.body.last.equal?(node)
        when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::OrNode, Prism::RescueModifierNode
          # The value goes on to what is around it.
        when Prism::IfNode, Prism::UnlessNode
          return true if above.predicate.equal?(node)
        when Prism::AndNode
          return true if above.left.equal?(node)
        when Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode, Prism::EmbeddedStatementsNode
          return true
        when Prism::ForNode
          return true if above.statements.equal?(node)
          return false unless above.collection.equal?(node)
        when Prism::CaseNode, Prism::CaseMatchNode
          return false if above.predicate.equal?(node)
        when Prism::WhenNode, Prism::InNode
          return false unless above.statements.equal?(node)
        when Prism::RescueNode
          return false unless above.statements.equal?(node) || above.subsequent.equal?(node)
        when Prism::MultiWriteNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
          return false unless above.value.equal?(node)
          return false if retyped && !above.is_a?(Prism::MultiWriteNode)
        when Prism::CallNode
          return false unless above.receiver.equal?(node) && @reads.include?(above.name)
          return true unless @back.include?(above.name)

          retyped ||= RETYPED.include?(above.name)
        when Prism::ArgumentsNode
          return above.arguments.one? && !retyped && returned?(above)
        when Prism::DefNode
          return above.body.equal?(node) && !retyped
        else
          return false
        end
        node = above
      end
      false
    end

    # Whether the value of a node, or, where it holds other collections, one
    # that a call on it gives, ends a block or a lambda, leaves one early, or
    # is what a case asks each of its conditions of: code may then change it
    # where no call and no other name in the text says so.
    #: (Prism::Node, bool) -> bool
    def leaves?(node, nested)
      while (above = @above[node])
        case above
        when Prism::StatementsNode
          return false unless above.body.last.equal?(node)
        when Prism::BlockNode
          call = @above[above]
          return !(call.is_a?(Prism::CallNode) && @drops.(call))
        when Prism::LambdaNode, Prism::BreakNode, Prism::NextNode
          return true
        when Prism::CaseNode
          return true if above.predicate.equal?(node)
        when Prism::CaseMatchNode
          return true if above.predicate.equal?(node) && above.conditions.any? { |part| part.breadth_first_search { _1.is_a?(Prism::PinnedExpressionNode) || _1.is_a?(Prism::PinnedVariableNode) } }
        when Prism::IfNode, Prism::UnlessNode
          return false if above.predicate.equal?(node)
        when Prism::AndNode
          return false if above.left.equal?(node)
        when Prism::CallNode
          return false unless above.receiver.equal?(node) && (nested ? !COUNTS.include?(above.name) : @gives.include?(above.name))
        when Prism::ArgumentsNode
          break unless @above[above].is_a?(Prism::BreakNode) || @above[above].is_a?(Prism::NextNode)
        when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::OrNode, Prism::RescueModifierNode, Prism::RescueNode,
             Prism::WhenNode, Prism::InNode, Prism::MultiWriteNode, Prism::ForNode
          # The value goes on to what is around it.
        else
          return false
        end
        node = above
      end
      false
    end

    private

    # A return in a block or a lambda may end that alone, and hand its value
    # to code the text does not show.
    #: (Prism::Node) -> bool
    def returned?(arguments)
      above = @above[arguments]
      return false unless above.is_a?(Prism::ReturnNode)

      node = above #: Prism::Node?
      node = @above[node] until node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
      node.is_a?(Prism::DefNode)
    end
  end
end
