# frozen_string_literal: true

require "prism"

# One immutable source. Direct sends only. nil rejects the entire inventory.
module DecisionInventory
  module_function

  def sites(source, selector)
    parsed = Prism.parse(source)
    return unless parsed.success?
    queue = [parsed.value]
    rows = []
    until queue.empty?
      node = queue.pop
      queue.concat(node.compact_child_nodes)
      next unless node.is_a?(Prism::CallNode) && node.name == selector
      return if node.receiver || node.block || node.arguments&.arguments&.size != 1
      mode = nullable(node.arguments.arguments.first)
      return if mode.nil?
      rows << [node.message_loc.start_offset, mode]
    end
    rows.sort_by(&:first)
  end

  def nullable(arg)
    return false if arg.is_a?(Prism::IntegerNode)
    return unless arg.is_a?(Prism::CallNode) && arg.name == :Integer && !arg.receiver && !arg.block
    args = arg.arguments&.arguments
    return unless args && args.first.is_a?(Prism::StringNode)
    return false if args.size == 1
    return unless args.size == 2 && args.last.is_a?(Prism::KeywordHashNode)
    entries = args.last.elements
    pair = entries.first
    return unless entries.size == 1 && pair.is_a?(Prism::AssocNode) &&
                  pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == "exception"
    !pair.value.is_a?(Prism::TrueNode)
  end
end
