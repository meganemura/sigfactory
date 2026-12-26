# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../trees"
require_relative "misread_forms"

module Sigfactory
  # Pure: a Ruby text in, the defs that use the value of a condition which
  # the checkers type without all of what it can be out, with the lines of
  # the calls and instance variable writes in each, as MisreadForms gives
  # them. It knows Prism and nothing of Steep, files, or Rails.
  #
  # - `person&.name && 1`. Where the left side of an `and` is a safe call,
  #   the checkers take what it can be when false from the call alone, and
  #   leave out the nil of a receiver that is nil.
  # - `if (name = person&.name)`, with name read where the condition is
  #   false. The checkers hold the same of the local there.
  # - `(a && (b || c)) || d`. scarp 0.4.6 gives `bool` for a condition with
  #   a condition in it that ends in a third.
  #
  # A condition that only decides which way the code goes gives no value, so
  # it counts for nothing.
  module ConditionValues
    CONDITIONS = [Prism::AndNode, Prism::OrNode].freeze #: Array[singleton(Prism::Node)]

    # A text that may hold one.
    MAY = /&\.|(?:&&|\|\||\b(?:and|or)\b).*(?:&&|\|\||\b(?:and|or)\b)/m #: Regexp

    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.scan(text)
      return NextValues::NONE unless text.scrub.match?(MAY)

      result = Trees.of(text)
      return NextValues::NONE unless result.success?

      found = {} #: Hash[Prism::Node, String]
      found.compare_by_identity
      parents = {} #: Hash[Prism::Node, Prism::Node]
      parents.compare_by_identity
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.shift)
        node.compact_child_nodes.each do |child|
          parents[child] = node
          queue << child
        end
        if (node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)) && value?(node, parents)
          if node.is_a?(Prism::AndNode) && safe?(node.left)
            found[node] = "it uses the value of an `and` after a safe call"
          elsif three?(node)
            found[node] = "it uses the value of a condition that holds two more"
          end
        elsif node.is_a?(Prism::LocalVariableWriteNode) && safe?(node.value) && read_false?(node, parents)
          found[node] = "it reads `#{node.name}` where a condition with a safe call may be false"
        end
      end
      found.empty? ? NextValues::NONE : MisreadForms.gather(result.value) { found[_1] }
    end

    # Whether something takes the value of the node, and not only whether it
    # holds.
    # @rbs node: Prism::Node
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node]) -> bool
    def self.value?(node, parents)
      while (parent = parents[node])
        case parent
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode
          return false if node.equal?(parent.predicate) || parent.is_a?(Prism::WhileNode) || parent.is_a?(Prism::UntilNode)
        when Prism::StatementsNode
          return false unless node.equal?(parent.body.last)
        when Prism::CallNode
          return parent.name != :!
        when Prism::WhenNode
          asks = parents.fetch(parent)
          return !(asks.is_a?(Prism::CaseNode) && asks.predicate.nil?) unless node.equal?(parent.statements)
        when Prism::CaseNode
          return true if node.equal?(parent.predicate)
        when Prism::BlockNode
          call = parents[parent]
          return !(call.is_a?(Prism::CallNode) && NextValues::IGNORED.include?(call.name))
        when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::AndNode, Prism::OrNode
          # Its value is the parent's.
        else
          return !(parent.is_a?(Prism::ProgramNode) || parent.is_a?(Prism::ClassNode) || parent.is_a?(Prism::ModuleNode))
        end
        node = parent
      end
      false
    end

    # Whether the node, when false, may be what a safe call gave.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.safe?(node)
      case (inner = inside(node))
      when Prism::CallNode then inner.safe_navigation?
      when Prism::AndNode then safe?(inner.left) || safe?(inner.right)
      when Prism::OrNode then safe?(inner.right)
      else false
      end
    end

    # Whether the node holds a condition whose right side is one.
    # @rbs node: Prism::AndNode | Prism::OrNode
    #: (Prism::AndNode | Prism::OrNode) -> bool
    def self.three?(node)
      [node.left, node.right].any? do |side|
        inner = inside(side)
        (inner.is_a?(Prism::AndNode) || inner.is_a?(Prism::OrNode)) && CONDITIONS.any? { inside(inner.right).is_a?(_1) }
      end
    end

    # The node whose value the given one hands on.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.inside(node)
      case node
      when Prism::ParenthesesNode then inside(node.body)
      when Prism::BeginNode then inside(node.statements)
      when Prism::StatementsNode then inside(node.body.last)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then inside(node.value)
      else node
      end
    end

    # Whether the local is written in a condition and read anywhere but
    # where that condition holds.
    # @rbs write: Prism::LocalVariableWriteNode
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::LocalVariableWriteNode, Hash[Prism::Node, Prism::Node]) -> bool
    def self.read_false?(write, parents)
      asked, held = held(write, parents)
      return false unless asked

      scope = write #: Prism::Node
      scope = parents.fetch(scope) until NextValues::SCOPES.any? { scope.is_a?(_1) } || !parents.key?(scope)
      queue = [scope] #: Array[Prism::Node]
      while (node = queue.shift)
        next if held.any? { node.equal?(_1) }
        case node
        when Prism::LocalVariableReadNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          return true if node.name == write.name
        end

        queue.concat(node.compact_child_nodes)
      end
      false
    end

    # Whether a condition asks for the value of the write, and the nodes that
    # run only where it holds.
    # @rbs write: Prism::Node
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node]) -> [bool, Array[Prism::Node]]
    def self.held(write, parents)
      node = write
      asked = false
      held = [] #: Array[Prism::Node]
      while (parent = parents[node])
        case parent
        when Prism::ParenthesesNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::BeginNode
          # Its value is the parent's.
        when Prism::StatementsNode
          break unless node.equal?(parent.body.last)
        when Prism::AndNode
          asked = true
          held << parent.right if node.equal?(parent.left)
        when Prism::IfNode, Prism::WhileNode
          break unless node.equal?(parent.predicate)

          return [true, [*held, parent.statements].compact]
        when Prism::UnlessNode
          break unless node.equal?(parent.predicate)

          return [true, [*held, parent.else_clause].compact]
        when Prism::WhenNode
          return [asked || !node.equal?(parent.statements), held]
        when Prism::CallNode
          return [asked || parent.name == :!, held]
        when Prism::OrNode
          return [true, held]
        when Prism::UntilNode
          return [asked || node.equal?(parent.predicate), held]
        else
          break
        end
        node = parent
      end
      [asked, held]
    end
  end
end
