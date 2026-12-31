# frozen_string_literal: true

require "prism"

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  tree = Prism.parse_file(path)
  raise path unless tree.success?

  nodes = [tree.value]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::IndexOrWriteNode)

    counts[:indexed] += 1
    counts[:local] += 1 if node.receiver.is_a?(Prism::LocalVariableReadNode)
    counts[:single] += 1 if node.arguments&.arguments&.one?
    case node.value
    when Prism::ArrayNode then counts[:array] += 1
    when Prism::HashNode then counts[:hash] += 1
    when Prism::CallNode then counts[:call] += 1
    when Prism::LocalVariableReadNode then counts[:read] += 1
    end
  end
  nodes.grep(Prism::DefNode).each do |method|
    next unless method.body.is_a?(Prism::StatementsNode)

    seeds = method.body.body.grep(Prism::LocalVariableWriteNode).select do |write|
      write.value.is_a?(Prism::HashNode) && write.value.elements.empty?
    end
    next if seeds.empty?

    body = [method.body]
    body.each do |item|
      next if item.is_a?(Prism::DefNode) || item.is_a?(Prism::ClassNode) || item.is_a?(Prism::ModuleNode)

      body.concat(item.compact_child_nodes)
      next unless item.is_a?(Prism::IndexOrWriteNode) && item.receiver.is_a?(Prism::LocalVariableReadNode)
      next unless seeds.any? { |w| w.name == item.receiver.name && w.location.end_offset < item.location.start_offset }

      counts[:after_empty_hash] += 1
      counts[:array_after_empty_hash] += 1 if item.value.is_a?(Prism::ArrayNode)
    end
  end
end
p counts
