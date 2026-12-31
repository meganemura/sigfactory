# frozen_string_literal: true

require "prism"

# This groups syntactic sites. It does not resolve receiver identity.
counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  tree = Prism.parse_file(path)
  raise path unless tree.success?

  sites = Hash.new { |h, k| h[k] = [] }
  queue = [[tree.value, nil, nil]]
  queue.each do |node, owner, method|
    case node
    when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
      owner = node.location.start_offset
      method = nil
    when Prism::DefNode
      method = node
    end
    node.compact_child_nodes.each { |child| queue << [child, owner, method] }

    case node
    when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
         Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
         Prism::InstanceVariableAndWriteNode
      sites[[owner, node.name]] << [node, method]
    end
  end

  sites.each do |(owner, _name), entries|
    operators, others = entries.partition { |node, _| Prism::InstanceVariableOperatorWriteNode === node }
    counts[:operators] += operators.size
    next if operators.empty?

    increments = operators.select do |node, method|
      method && !method.receiver && %i[+ -].include?(node.binary_operator) && Prism::IntegerNode === node.value
    end
    counts[:literal_steps] += increments.size
    next unless owner && increments.size == operators.size && !others.empty?
    next unless others.all? do |node, method|
      method && !method.receiver && method.name == :initialize &&
        Prism::InstanceVariableWriteNode === node && Prism::IntegerNode === node.value
    end

    counts[:groups] += 1
    counts[:steps_in_groups] += increments.size
  end
end
p counts
