# frozen_string_literal: true

require "prism"

def empty?(node, kind)
  node.is_a?(kind) && node.elements.empty?
end

def local_write?(node, name)
  node.type.to_s.match?(/local_variable_.*(write|target)_node/) && node.name == name
end

def shadow?(node, name)
  node.type.to_s.end_with?("parameter_node", "block_local_variable_node") &&
    node.respond_to?(:name) && node.name == name
end

def scan(method, counts)
  return unless method.body.is_a?(Prism::StatementsNode)

  statements = method.body.body
  seeds = statements.grep(Prism::LocalVariableWriteNode).select { |w| empty?(w.value, Prism::HashNode) }
  return if seeds.empty?

  body = [method.body]
  parents = {}.compare_by_identity
  body.each do |n|
    next if n.is_a?(Prism::DefNode) || n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode)

    n.compact_child_nodes.each do |child|
      parents[child] = n
      body << child
    end
  end

  sites = body.grep(Prism::IndexOrWriteNode).select do |site|
    site.receiver.is_a?(Prism::LocalVariableReadNode) &&
      seeds.any? { |w| w.name == site.receiver.name && w.location.end_offset < site.location.start_offset }
  end
  sites.group_by { |s| s.receiver.name }.each do |name, group|
    counts[:seed] += group.size
    next unless body.count { |n| local_write?(n, name) } == 1
    next if body.any? { |n| shadow?(n, name) || %i[lambda_node def_node class_node module_node singleton_class_node].include?(n.type) }
    next if body.grep(Prism::CallNode).any? { |c| %i[binding eval local_variable_set local_variable_get].include?(c.name) }

    counts[:scope] += group.size
    reads = body.grep(Prism::LocalVariableReadNode).select { |r| r.name == name }
    next unless reads.all? { |r| r.equal?(statements.last) || group.any? { |s| s.receiver.equal?(r) } }

    counts[:limited] += group.size
    next unless reads.any? { |r| r.equal?(statements.last) }
    next unless group.all? { |s| empty?(s.value, Prism::ArrayNode) }

    counts[:groups] += 1
    counts[:no_return] += 1 if body.none? { |n| n.is_a?(Prism::ReturnNode) }
    counts[:sites] += group.size
    group.each do |site|
      key = site.arguments&.arguments&.first
      counts[:tuple_key] += 1 if key.is_a?(Prism::ArrayNode)
      parent = parents[site]
      parent = parents[parent] while parent.is_a?(Prism::StatementsNode) || parent.is_a?(Prism::ParenthesesNode)
      counts[parent.is_a?(Prism::CallNode) ? parent.name : :other] += 1
    end
  end
end

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  tree = Prism.parse_file(path)
  raise path unless tree.success?

  nodes = [tree.value]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    scan(n, counts) if n.is_a?(Prism::DefNode)
  end
end
p counts
