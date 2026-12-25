# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: the nodes from a def down to a call in, the outermost first, the
  # tests that hold where the call runs out: on the right of `&&`, in the
  # branch of an `if`, or after a `return unless`. It says what the text
  # shows and nothing of what runs between the test and the call. It knows
  # Prism and nothing of Steep or files.
  module Conditions
    # A test, whether it came out as true, and whether the call is in a block
    # that does not hold the test, which may run later or on another object.
    Held = Data.define(
      :test, #: Prism::Node
      :truth, #: bool
      :outside #: bool
    )

    BLOCKS = [Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs path: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Held]
    def self.holding(path)
      found = [] #: Array[Held]
      path.each_cons(2) do |node, inner|
        next if node.nil? || inner.nil?

        found.map! { _1.with(outside: true) } if BLOCKS.any? { _1 === node }
        case node
        when Prism::AndNode then found.concat(said(node.left, true)) if inner.equal?(node.right)
        when Prism::OrNode then found.concat(said(node.left, false)) if inner.equal?(node.right)
        when Prism::IfNode then found.concat(said(node.predicate, inner.equal?(node.statements))) unless inner.equal?(node.predicate)
        when Prism::UnlessNode then found.concat(said(node.predicate, !inner.equal?(node.statements))) unless inner.equal?(node.predicate)
        when Prism::WhileNode, Prism::UntilNode
          # The body of `begin ... end while` runs ahead of the test.
          found.concat(said(node.predicate, node.is_a?(Prism::WhileNode))) if inner.equal?(node.statements) && !node.begin_modifier?
        when Prism::StatementsNode
          node.body.take_while { !_1.equal?(inner) }.each { found.concat(after(_1)) }
        end
      end
      found
    end

    # What holds after a statement that leaves the code otherwise.
    # @rbs statement: Prism::Node
    #: (Prism::Node) -> Array[Held]
    def self.after(statement)
      case statement
      when Prism::IfNode then return said(statement.predicate, false) if statement.subsequent.nil? && leaves?(statement.statements)
      when Prism::UnlessNode then return said(statement.predicate, true) if statement.else_clause.nil? && leaves?(statement.statements)
      when Prism::OrNode then return said(statement.left, true) if leaves?(statement.right)
      when Prism::AndNode then return said(statement.left, false) if leaves?(statement.right)
      end
      []
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.leaves?(node)
      node = node.body.last if node.is_a?(Prism::StatementsNode)
      case node
      when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode then true
      when Prism::CallNode then node.receiver.nil? && node.name == :raise
      else false
      end
    end

    # What the condition says where it is true, or where it is false.
    # @rbs condition: Prism::Node
    # @rbs holds: bool
    #: (Prism::Node, bool) -> Array[Held]
    def self.said(condition, holds)
      case condition
      when Prism::ParenthesesNode
        body = condition.body
        only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1
        return said(only, holds) if only
      when Prism::AndNode then return holds ? said(condition.left, true) + said(condition.right, true) : []
      when Prism::OrNode then return said(condition.left, false) + said(condition.right, false) unless holds
      when Prism::CallNode
        receiver = condition.receiver
        # `parcel&.!` is nil for nil too, so its no says nothing.
        return receiver && (holds || !condition.safe_navigation?) ? said(receiver, !holds) : [] if condition.name == :!
      end
      [Held.new(test: condition, truth: holds, outside: false)]
    end
  end
end
