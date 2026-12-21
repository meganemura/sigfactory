# frozen_string_literal: true

require "prism"

# Pass a call node from an error-free parse. Only emit indices, never source text.
module RecordSyntax
  module_function

  def extract(node, symbols: [])
    return unless call?(node, :merge) && !node.block
    receiver = node.receiver
    return unless receiver.is_a?(Prism::LocalVariableReadNode)
    hash = node.arguments.arguments.first
    return unless hash.is_a?(Prism::KeywordHashNode) && hash.elements.size == 1
    pair = hash.elements.first
    return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)

    keys = [pair.key.unescaped.to_sym]
    term = read(pair.value, receiver, keys, 0, symbols)
    [keys, term] if term
  end

  def call?(node, name)
    node.is_a?(Prism::CallNode) && node.name == name && !node.safe_navigation? &&
      node.arguments&.arguments&.size == 1
  end

  def read(node, root, keys, depth, symbols)
    return if depth > 16
    return ".null" if node.is_a?(Prism::NilNode)
    if node.is_a?(Prism::SymbolNode)
      id = symbols.index(node.unescaped.to_sym)
      return id && ".symbol #{id}"
    end
    return unless call?(node, :[]) || call?(node, :fetch)
    local = node.receiver
    return unless local.is_a?(Prism::LocalVariableReadNode) &&
                  local.name == root.name && local.depth == root.depth + depth
    key = node.arguments.arguments.first
    return unless key.is_a?(Prism::SymbolNode)
    name = key.unescaped.to_sym
    keys << name unless keys.include?(name)
    index = keys.index(name)
    return ".index #{index}" if node.name == :[] && !node.block
    block = node.block
    return unless node.name == :fetch && block.is_a?(Prism::BlockNode) && !block.parameters
    return unless block.body.is_a?(Prism::StatementsNode) && block.body.body.size == 1
    body = read(block.body.body.first, root, keys, depth + 1, symbols)
    ".fallback #{index} (#{body})" if body
  end
end
