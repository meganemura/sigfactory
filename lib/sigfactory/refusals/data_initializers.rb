# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../trees"

module Sigfactory
  # In a Data.define block, super in initialize calls the initializer
  # generated for the members. The checker sees Data's empty initializer.
  module DataInitializers
    # @rbs diagnostic: Diagnostic
    # @rbs facts: Facts
    #: (Diagnostic, Facts) { (String) -> String? } -> bool
    def self.taken?(diagnostic, facts)
      return false unless diagnostic.id == "Ruby::UnexpectedKeywordArgument"

      text = yield diagnostic.path
      return false unless text && text.include?("super")

      Trees.parse(text).value.statements.body.any? do |assignment|
        next false unless assignment.is_a?(Prism::ConstantWriteNode)

        call = assignment.value
        next false unless call.is_a?(Prism::CallNode) && call.name == :define && ["Data", "::Data"].include?(call.receiver&.slice.to_s)

        record = facts.namespace(assignment.name.to_s)&.record
        block = call.block
        next false unless record && record.kind == "data" && block.is_a?(Prism::BlockNode)
        next false unless block.body.is_a?(Prism::StatementsNode)

        block.body.body.any? do |node|
          next false unless node.is_a?(Prism::DefNode) && !node.receiver && node.name == :initialize && node.body.is_a?(Prism::StatementsNode)

          node.body.body.any? { |line| keywords?(line, record.fields, diagnostic) }
        end
      end
    end

    # @rbs node: Prism::Node
    # @rbs fields: Array[String]
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Array[String], Diagnostic) -> bool
    def self.keywords?(node, fields, diagnostic)
      return false unless node.is_a?(Prism::SuperNode)

      hash, *other = node.arguments&.arguments || []
      return false unless other.empty? && hash.is_a?(Prism::KeywordHashNode)

      keys = hash.elements.filter_map { |pair| pair.key.unescaped if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
      keys.size == hash.elements.size && keys.sort == fields.sort &&
        hash.elements.any? { [_1.location.start_line, _1.location.start_character_column] == [diagnostic.line, diagnostic.column] }
    end
  end
end
