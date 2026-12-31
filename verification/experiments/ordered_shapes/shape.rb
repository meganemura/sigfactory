# frozen_string_literal: true

require "prism"

# Only the body of a generated single-expression method is accepted.
# The input table supplies class tags and, separately, exact key facts.
class Shape
  class Unknown < StandardError; end

  def initialize(body)
    if Prism::Node === body
      @body = body
      return
    end

    parsed = Prism.parse("def pack(x, y) = #{body}")
    raise unless parsed.success?

    root = parsed.value.statements.body
    raise unless root.one? && Prism::DefNode === root.first
    statements = root.first.body.body
    raise unless statements.one?

    @body = statements.first
  end

  def predict(tags, keys = {})
    visit(@body, tags, keys)
  rescue Unknown, KeyError
    nil
  end

  private

  def key_for(node, keys)
    case node
    when Prism::SymbolNode then node.unescaped.to_sym
    when Prism::IntegerNode then node.value
    when Prism::LocalVariableReadNode
      key = keys.fetch(node.name)
      raise Unknown unless [Integer, Symbol, String, NilClass].include?(key.class)

      key
    else raise Unknown
    end
  end

  def visit(node, tags, keys)
    case node
    when Prism::ArrayNode
      node.elements.map { |child| visit(child, tags, keys) }
    when Prism::HashNode
      node.elements.each_with_object({}) do |pair, result|
        raise Unknown unless Prism::AssocNode === pair

        key = key_for(pair.key, keys)
        result[key] = visit(pair.value, tags, keys)
      end
    when Prism::IntegerNode then Integer
    when Prism::StringNode then String
    when Prism::SymbolNode then Symbol
    when Prism::NilNode then NilClass
    when Prism::LocalVariableReadNode then tags.fetch(node.name)
    when Prism::CallNode
      raise Unknown if node.arguments || node.block || node.safe_navigation?
      receiver = node.receiver
      raise Unknown unless receiver.nil? || Prism::LocalVariableReadNode === receiver

      tags.fetch([receiver&.name, node.name])
    else raise Unknown
    end
  end
end
