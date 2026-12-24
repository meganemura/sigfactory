# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The locals that hold a value by the time a `rescue` runs:
  #
  #     def charge
  #       tries ||= 0
  #       pay
  #     rescue Timeout::Error
  #       tries += 1
  #       retry if tries < 3
  #     end
  #
  # The checker takes every local that the body writes for one that may be nil
  # in the `rescue`, since any line of the body may have raised. A line that
  # writes a number out cannot, and the first lines run each time. `edits`
  # writes `raise unless(tries);` at the head of the clause, and the checker
  # then says what is left of its refusals.
  #
  # Every write of the local in the def has to give it such a value, or to go
  # on from it as `+=` does.
  #
  # It is pure: a node in, the places of the text and what to write there out
  # (LiteralShapes). It knows Prism and nothing of Steep or files.
  module RescuedLocals
    # A value that is written out, neither nil nor false, and made with no
    # method of the app.
    VALUES = [Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode, Prism::TrueNode].freeze #: Array[singleton(Prism::Node)]
    LISTS = [Prism::ArrayNode, Prism::HashNode].freeze #: Array[singleton(Prism::Node)]

    STEPS = %i[+ - * <<].freeze #: Array[Symbol]

    # The places for a `begin`, or the body of a def, each as FilteredLists
    # gives it. scope is the def, class, or file around it.
    # @rbs node: Prism::BeginNode
    # @rbs scope: Prism::Node
    #: (Prism::BeginNode, Prism::Node) -> Array[FilteredLists::place]
    def self.edits(node, scope)
      names = first_writes(node.statements)
      names -= other_writes(scope, names) unless names.empty?
      return [] if names.empty?

      clauses = [node.ensure_clause] #: Array[(Prism::EnsureNode | Prism::RescueNode)?]
      # @type var clause: Prism::RescueNode?
      clause = node.rescue_clause
      while clause
        clauses << clause
        clause = clause.subsequent
      end
      clauses.filter_map do |one|
        body = one&.statements or next
        FilteredLists.front(body.location, "raise unless(#{names.join("&&")});")
      end
    end

    # The locals that the first lines write, which nothing can keep from it.
    # @rbs body: Prism::StatementsNode?
    #: (Prism::StatementsNode?) -> Array[Symbol]
    def self.first_writes(body)
      lines = body&.body || [] #: Array[Prism::Node]
      lines.take_while { written(_1) }.filter_map { written(_1) }.uniq
    end
    private_class_method :first_writes

    # The local that a statement writes such a value to.
    # @rbs line: Prism::Node
    #: (Prism::Node) -> Symbol?
    def self.written(line)
      return unless line.is_a?(Prism::LocalVariableWriteNode) || line.is_a?(Prism::LocalVariableOrWriteNode)

      value = line.value
      line.name if VALUES.include?(value.class) || (LISTS.include?(value.class) && value.compact_child_nodes.empty?)
    end
    private_class_method :written

    # The locals among them that a line gives another value, or that are
    # another variable in a block.
    # @rbs scope: Prism::Node
    # @rbs names: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> Array[Symbol]
    def self.other_writes(scope, names)
      found = [] #: Array[Symbol]
      waiting = [scope] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode then found << node.name unless written(node)
        when Prism::LocalVariableOperatorWriteNode then found << node.name unless STEPS.include?(node.binary_operator)
        when Prism::LocalVariableTargetNode, Prism::LocalVariableAndWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::BlockLocalVariableNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
          found << node.name
        end
      end
      found & names
    end
    private_class_method :other_writes
  end
end
