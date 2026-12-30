# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # In `class Image < Struct.new(:path, :width)`, super in initialize calls the
  # initializer that Struct made, which takes a value for each member and no
  # more. The checker sees the one of Object, which takes none.
  #
  # Only a super whose arguments are all written out one by one is read: a
  # splat hides how many there are. One value too many raises, so its finding
  # stays, and so does each value where the members take keywords alone. A
  # module that the class mixes in, or a block given to `Struct.new`, may hold
  # another initialize, which super would find first.
  #
  # It is pure: a diagnostic, a text, and the facts in. It knows Prism and
  # nothing of Steep or files.
  module StructInitializers
    # @rbs diagnostic: Diagnostic
    # @rbs facts: Facts
    #: (Diagnostic, Facts) { (String) -> String? } -> bool
    def self.taken?(diagnostic, facts)
      return false unless diagnostic.id == "Ruby::UnexpectedPositionalArgument"

      text = yield diagnostic.path
      return false unless text && text.include?("super") && text.include?("Struct")

      given(Trees.parse(text).value, []) do |name, arguments|
        next unless arguments.any? { [_1.location.start_line, _1.location.start_character_column] == [diagnostic.line, diagnostic.column] }

        owner = facts.namespace(name)
        record = owner&.record
        return !!(owner && record && record.kind == "struct" && !record.keyword_init && owner.includes.empty? && owner.prepends.empty? && arguments.size <= record.fields.size)
      end
      false
    end

    # The arguments of each super in the initialize of a class that is written
    # below a `Struct.new`, with the name of the class.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (String, Array[Prism::Node]) -> void
    #: (Prism::Node, Array[String]) { (String, Array[Prism::Node]) -> void } -> void
    def self.given(node, nesting, &block)
      case node
      when Prism::ModuleNode, Prism::ClassNode
        path = node.constant_path.slice
        nesting = path.start_with?("::") ? [path.delete_prefix("::")] : [*nesting, path]
        body = node.body
        if node.is_a?(Prism::ClassNode) && made?(node.superclass) && body.is_a?(Prism::StatementsNode)
          body.body.each { |one| supers(one.body) { |arguments| yield nesting.join("::"), arguments } if one.is_a?(Prism::DefNode) && one.name == :initialize && !one.receiver }
        end
      when Prism::DefNode, Prism::SingletonClassNode then return
      end
      node.compact_child_nodes.each { given(_1, nesting, &block) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.made?(node) = node.is_a?(Prism::CallNode) && node.name == :new && node.block.nil? && %w[Struct ::Struct].include?(node.receiver&.slice.to_s)

    # @rbs node: Prism::Node?
    # @rbs &block: (Array[Prism::Node]) -> void
    #: (Prism::Node?) { (Array[Prism::Node]) -> void } -> void
    def self.supers(node, &block)
      return if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::SingletonClassNode)

      if node.is_a?(Prism::SuperNode)
        arguments = node.arguments&.arguments || []
        yield arguments if arguments.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      end
      node.compact_child_nodes.each { supers(_1, &block) }
    end
  end
end
