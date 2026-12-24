# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "shape"
require_relative "../trees"

module Sigfactory
  module DataShapes
    # A Ruby text in, the shape of each `let` of a StrongJSON schema that a
    # constant holds out, by its name in the code (`Schema.order`). It runs
    # nothing, so a part that is no call of StrongJSON's own words is Any.
    #
    # The shape is of the data that goes into `coerce`, which reads mappings
    # by symbols: the YAML is loaded with symbolize_names. What `coerce` gives
    # back is typed by the signatures that StrongJSON ships.
    class StrongJsonText
      PLAIN = {
        string: [:string], integer: [:integer], number: %i[integer float], boolean: [:boolean],
        numeric: %i[integer float string], symbol: %i[string symbol]
      }.freeze #: Hash[Symbol, Array[Symbol]]

      # @rbs @text: String

      #: (String) -> void
      def initialize(text)
        @text = text
      end

      #: () -> Hash[String, Shape::t]
      def shapes
        found = {} #: Hash[String, Shape::t]
        nodes = [Trees.parse(@text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantPathWriteNode)

          name = node.is_a?(Prism::ConstantWriteNode) ? node.name.to_s : node.target.slice
          lets(schema(node.value)).each { |let, shape| found["#{name}.#{let}"] = shape }
        end
        found
      end

      private

      # The block of `StrongJSON.new do`, also behind the cast `_ =` that
      # StrongJSON's README asks for.
      #: (Prism::Node) -> Prism::BlockNode?
      def schema(value)
        return schema(value.value) if value.is_a?(Prism::LocalVariableWriteNode)
        return unless value.is_a?(Prism::CallNode) && value.name == :new && value.receiver&.slice&.delete_prefix("::") == "StrongJSON"

        block = value.block
        block if block.is_a?(Prism::BlockNode)
      end

      # A let sees the ones above it, and hides a word of StrongJSON's.
      #: (Prism::BlockNode?) -> Hash[Symbol, Shape::t]
      def lets(block)
        body = block&.body
        known = {} #: Hash[Symbol, Shape::t]
        return known unless body.is_a?(Prism::StatementsNode)

        body.body.each do |call|
          next unless call.is_a?(Prism::CallNode) && call.name == :let && call.receiver.nil?

          name, type = call.arguments&.arguments
          known[name.unescaped.to_sym] = read(type, known) if name.is_a?(Prism::SymbolNode)
        end
        known
      end

      #: (Prism::Node?, Hash[Symbol, Shape::t]) -> Shape::t
      def read(node, known)
        return Shape::Any.new unless node.is_a?(Prism::CallNode)

        receiver = node.receiver
        return unknown_keys(node, read(receiver, known)) if receiver

        arguments = node.arguments&.arguments || []
        return known.fetch(node.name) if arguments.empty? && known.key?(node.name)

        word = node.name.to_s.delete_suffix("?").to_sym
        shape = said(word, arguments, known)
        node.name.end_with?("?") || word == :optional ? maybe(shape) : shape
      end

      #: (Symbol, Array[Prism::Node], Hash[Symbol, Shape::t]) -> Shape::t
      def said(word, arguments, known)
        first = arguments.first
        case word
        when :optional then read(first, known)
        when :array then Shape::ListOf.new(item: read(first, known))
        when :hash then Shape::MapOf.new(key: Symbol, item: read(first, known))
        when :object then object(first, known)
        when :enum then Shape::OneOf.new(shapes: arguments.grep_v(Prism::KeywordHashNode).map { read(_1, known) })
        when :literal then literal(first)
        else
          return Shape::Any.new unless PLAIN.key?(word)

          Shape::OneOf.new(shapes: PLAIN.fetch(word).map { Shape::Plain.new(name: _1) })
        end
      end

      # A key whose value may be nil may also be absent: StrongJSON reads it
      # with `[]`.
      #: (Prism::Node?, Hash[Symbol, Shape::t]) -> Shape::t
      def object(fields, known)
        return Shape::Fields.new(required: {}, optional: {}, open: true) if fields.nil?
        return Shape::Any.new unless fields.is_a?(Prism::KeywordHashNode) || fields.is_a?(Prism::HashNode)

        read = {} #: Hash[untyped, Shape::t]
        fields.elements.each do |pair|
          key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
          return Shape::Any.new unless pair.is_a?(Prism::AssocNode) && key.is_a?(Prism::SymbolNode)

          read[key.unescaped.to_sym] = read(pair.value, known)
        end
        optional, required = read.partition { |_, shape| shape.misses(nil, "$").empty? }
        Shape::Fields.new(required: required.to_h, optional: optional.to_h, open: false)
      end

      # `ignore` and `reject` say which other keys pass. Only a bare `reject`
      # lets none pass.
      #: (Prism::CallNode, Shape::t) -> Shape::t
      def unknown_keys(call, shape)
        return Shape::Any.new unless %i[ignore reject].include?(call.name) && shape.is_a?(Shape::Fields)

        Shape::Fields.new(required: shape.required, optional: shape.optional, open: call.name == :ignore || !call.arguments.nil?)
      end

      #: (Prism::Node?) -> Shape::t
      def literal(node)
        case node
        when Prism::StringNode then Shape::Constant.new(value: node.unescaped)
        when Prism::SymbolNode then Shape::Constant.new(value: node.unescaped.to_sym)
        when Prism::IntegerNode, Prism::FloatNode then Shape::Constant.new(value: node.value)
        when Prism::TrueNode then Shape::Constant.new(value: true)
        when Prism::FalseNode then Shape::Constant.new(value: false)
        when Prism::NilNode then Shape::Constant.new(value: nil)
        else Shape::Any.new
        end
      end

      #: (Shape::t) -> Shape::t
      def maybe(shape) = Shape::OneOf.new(shapes: [shape, Shape::Plain.new(name: :null)])
    end
  end
end
