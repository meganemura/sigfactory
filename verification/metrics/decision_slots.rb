# frozen_string_literal: true

require_relative "decision_inventory"

module DecisionSlots
  module_function

  # slot is nil for a single positional formal or the sole keyword name.
  def extract(source, selector, slot: nil)
    result = Prism.parse(source)
    return unless result.success?
    rows = []
    queue = [[result.value, nil]]
    until queue.empty?
      node, previous = queue.pop
      if node.is_a?(Prism::StatementsNode)
        node.body.each_with_index { |child, i| queue << [child, i.zero? ? nil : node.body[i - 1]] }
      else
        node.compact_child_nodes.each { |child| queue << [child, nil] }
      end
      next unless node.is_a?(Prism::CallNode) && node.name == selector
      return if node.receiver || node.block || node.arguments&.arguments&.size != 1
      arg = node.arguments.arguments.first
      if slot
        return unless arg.is_a?(Prism::KeywordHashNode) && arg.elements.size == 1
        pair = arg.elements.first
        return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) &&
                      pair.key.unescaped.to_sym == slot
        arg = pair.value
      end
      if arg.is_a?(Prism::LocalVariableReadNode)
        arg = parallel(previous, arg)
        return unless arg
      end
      mode = DecisionInventory.nullable(arg)
      return if mode.nil?
      rows << [node.message_loc.start_offset, slot, arg.location.start_offset, mode]
    end
    rows.sort_by(&:first)
  end

  def parallel(node, arg)
    return unless node.is_a?(Prism::MultiWriteNode) && !node.rest && node.rights.empty?
    return unless node.lefts.all? { |n| n.is_a?(Prism::LocalVariableTargetNode) && n.depth.zero? }
    names = node.lefts.map(&:name)
    return unless arg.depth.zero? && names.uniq == names && names.include?(arg.name)
    rhs = node.value
    return unless rhs.is_a?(Prism::ArrayNode) && !rhs.opening_loc && rhs.elements.size == names.size
    return unless rhs.elements.all? { |n| !DecisionInventory.nullable(n).nil? }

    rhs.elements.fetch(names.index(arg.name))
  end
end
