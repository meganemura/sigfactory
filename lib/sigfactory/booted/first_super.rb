# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Whether a def hands what it was given to the method it stands in front of
  # before it does anything to it: it starts with a bare `super`, or with
  # plain values it keeps in instance variables and then `super`, as in
  #
  #     def initialize(attributes = nil)
  #       @reminded = false
  #       super
  #       self.placed_at ||= Time.current
  #     end
  #
  # What the method behind it refuses is then refused here too. A def that
  # works on its arguments first may turn them into what that method takes.
  #
  # Knows Prism and nothing of Rails, files, or Steep: a text and the line a
  # def starts on in, a yes or no out.
  module FirstSuper
    # The values that run nothing.
    PLAIN = [Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode, Prism::HashNode, Prism::ArrayNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs text: String
    # @rbs name: String
    # @rbs line: Integer
    #: (String, String, Integer) -> bool
    def self.first?(text, name, line)
      result = Trees.parse(text)
      return false unless result.success?

      queue = [result.value] #: Array[Prism::Node]
      found = [] #: Array[Prism::DefNode]
      while (node = queue.pop)
        found << node if node.is_a?(Prism::DefNode) && node.name.to_s == name && node.location.start_line == line
        queue.concat(node.compact_child_nodes)
      end
      found.size == 1 && found.all? { hands_on?(_1) }
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.hands_on?(node)
      defaults = (node.parameters&.optionals || []) + (node.parameters&.keywords || [])
      return false unless defaults.all? do |one|
        next true if one.is_a?(Prism::RequiredKeywordParameterNode)

        plain?(one.value)
      end

      body = node.body
      body = body.statements if body.is_a?(Prism::BeginNode) && body.rescue_clause.nil? && body.ensure_clause.nil?
      return false unless body.is_a?(Prism::StatementsNode)

      first = body.body.find { !(_1.is_a?(Prism::InstanceVariableWriteNode) && plain?(_1.value)) }
      # A statement that keeps what super gives.
      first = first.value if first.is_a?(Prism::LocalVariableWriteNode) || first.is_a?(Prism::InstanceVariableWriteNode)
      first.is_a?(Prism::ForwardingSuperNode)
    end
    private_class_method :hands_on?

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.plain?(node) = PLAIN.include?(node.class) && node.compact_child_nodes.empty?
    private_class_method :plain?
  end
end
