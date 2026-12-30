# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "test_nils"
require_relative "../trees"

module Sigfactory
  # The calls whose nil the same line answers:
  #
  #     @address = lookup(link.host) rescue nil
  #
  # Where `link` is nil, the call raises a NoMethodError, which such a
  # `rescue` takes, and the line has the value written behind it. So the
  # author wrote what the nil gives, and nothing is left to say. Only a plain
  # value counts, since any other may raise again: `rescue link.host`.
  #
  # The refusal has to be of a nil. `link.hsot` is refused for the class of the
  # link too, so it stays, though the `rescue` hides it as well.
  #
  # A block, a def, or a lambda in the line ends the search: it may run once
  # the line is done.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class RescuedCalls
    # The values that never raise.
    PLAIN = [Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode].freeze #: Array[Class]

    LATER = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[Class]

    # @rbs @text: ^(String) -> String?

    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> void
    def initialize(&text)
      @text = text
    end

    # @rbs row: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(row)
      text = @text.call(row.path) or return false
      return false unless TestNils.nil?(row) && text.include?("rescue")

      inside?(Trees.of(text).value, row, false)
    end

    private

    # Whether the refused call stands in a line that answers its nil.
    # @rbs node: Prism::Node
    # @rbs row: Diagnostic
    # @rbs answered: bool
    #: (Prism::Node, Diagnostic, bool) -> bool
    def inside?(node, row, answered)
      answered = false if LATER.include?(node.class)
      return true if answered && node.is_a?(Prism::CallNode) && at?(TestNils.place(node), row)
      if node.is_a?(Prism::RescueModifierNode)
        return inside?(node.expression, row, PLAIN.include?(node.rescue_expression.class)) || inside?(node.rescue_expression, row, answered)
      end

      node.compact_child_nodes.any? { inside?(_1, row, answered) }
    end

    # @rbs place: Prism::Location?
    # @rbs row: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, row) = !place.nil? && place.start_line == row.line && place.start_character_column == row.column
  end
end
