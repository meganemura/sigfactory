# frozen_string_literal: true

require "prism"

def walk(root)
  nodes = [root]
  nodes.each { |node| nodes.concat(node.compact_child_nodes) }
end

def result_use(node, parents)
  while (parent = parents[node])
    case parent
    when Prism::StatementsNode
      return :discarded unless parent.body.last == node
    when Prism::BlockNode
      return :block
    when Prism::IfNode, Prism::UnlessNode
      return :other if parent.predicate == node
    when Prism::ElseNode, Prism::ParenthesesNode
      # Propagate a branch or grouped expression to its consumer.
    else
      return :other
    end
    node = parent
  end
  :other
end

DYNAMIC = %i[binding eval local_variable_set send public_send __send__ instance_eval class_eval module_eval].freeze
CONTROL = %i[def_node lambda_node rescue_node ensure_node return_node].freeze

def inventory(method, counts)
  return unless Prism::StatementsNode === method.body

  list = method.body.body
  tail = list.last
  return unless Prism::LocalVariableReadNode === tail

  counts[:local_tail] += 1
  name = tail.name
  write = list.reverse.find { |n| Prism::LocalVariableWriteNode === n && n.name == name }
  return unless write && Prism::ArrayNode === write.value && write.value.elements.empty?

  nodes = walk(method)
  return if nodes.any? do |node|
    node != write && node.respond_to?(:name) && node.name == name &&
      node.type.to_s.match?(/local_variable.*(?:write|target)|parameter_node|block_local_variable/)
  end
  return if nodes.drop(1).any? { |n| CONTROL.include?(n.type) }

  calls = nodes.grep(Prism::CallNode)
  return if calls.any? { |call| DYNAMIC.include?(call.name) }

  counts[:empty_array] += 1
  reads = nodes.grep(Prism::LocalVariableReadNode).select { |n| n.name == name && n != tail }
  return if reads.empty?

  parents = {}
  nodes.each { |node| node.compact_child_nodes.each { |child| parents[child] = node } }
  uses = reads.map do |read|
    call = parents.fetch(read)
    return unless Prism::CallNode === call && call.receiver == read && call.name == :<< && !call.block

    args = call.arguments&.arguments
    return unless args&.one? && !(Prism::SplatNode === args.first)

    result_use(call, parents)
  end
  counts[:methods] += 1
  counts[:append_sites] += uses.size
  counts[uses.include?(:other) ? :other : uses.include?(:block) ? :block : :discarded] += 1
end

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  parsed = Prism.parse_file(path)
  raise unless parsed.success?

  counts[:files] += 1
  walk(parsed.value).grep(Prism::DefNode).each { |method| inventory(method, counts) }
end
p counts
