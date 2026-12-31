# frozen_string_literal: true

require "prism"

counts = Hash.new(0)
counts[:reads_slot] = 0
Dir["lib/**/*.rb"].sort.each do |path|
  tree = Prism.parse_file(path)
  raise path unless tree.success?

  parents = {}.compare_by_identity
  nodes = [tree.value]
  nodes.each do |node|
    node.compact_child_nodes.each do |child|
      parents[child] = node
      nodes << child
    end
    next unless node.is_a?(Prism::InstanceVariableOrWriteNode)

    counts[:writes] += 1
    parent = parents[node]
    if parent.is_a?(Prism::StatementsNode) && parents[parent].is_a?(Prism::DefNode)
      counts[:direct] += 1
      counts[:last] += 1 if parent.body.last.equal?(node)
      counts[:alone] += 1 if parent.body.one?
    end

    rhs = [node.value]
    rhs.each { |part| rhs.concat(part.compact_child_nodes) }
    reads = rhs.grep(Prism::InstanceVariableReadNode)
    counts[:reads_slot] += 1 if reads.any? { |r| r.name == node.name }
    counts[:any_read] += 1 unless reads.empty?
    counts[:direct_copy] += 1 if node.value.is_a?(Prism::InstanceVariableReadNode)
    counts[:call] += 1 if rhs.any? { |part| part.is_a?(Prism::CallNode) }
  end
end
p counts
