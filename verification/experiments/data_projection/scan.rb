# frozen_string_literal: true

require "prism"

def inventory(node, scope, rows, methods, blocked)
  case node
  when Prism::ModuleNode, Prism::ClassNode
    name = node.constant_path.slice
    scope = name.start_with?("::") ? name.delete_prefix("::") : [scope, name].compact.join("::")
  when Prism::SingletonClassNode
    return
  when Prism::DefNode
    methods[scope] << node.name if !node.receiver && scope
    return
  when Prism::ConstantWriteNode
    call = node.value
    if Prism::CallNode === call && call.name == :define && %w[Data ::Data].include?(call.receiver&.slice)
      owner = [scope, node.name].compact.join("::")
      args = call.arguments&.arguments.to_a
      if args.empty? || !args.all? { |arg| Prism::SymbolNode === arg }
        blocked[:dynamic_or_empty] += 1
      else
        rows[owner] << args.map { |arg| arg.unescaped.to_sym }
      end
      inventory(call.block, owner, rows, methods, blocked) if call.block
      return
    end
  end
  node.compact_child_nodes.each { |child| inventory(child, scope, rows, methods, blocked) }
end

counts = Hash.new(0)
rows = Hash.new { |h, k| h[k] = [] }
methods = Hash.new { |h, k| h[k] = [] }
Dir["lib/**/*.rb"].sort.each do |path|
  parsed = Prism.parse_file(path)
  raise unless parsed.success?

  inventory(parsed.value, nil, rows, methods, counts)
  counts[:files] += 1
end
rows.each do |owner, lists|
  unless lists.one?
    counts[:repeated] += 1
    next
  end
  names = lists.first
  defined = methods[owner]
  counts[:unique] += 1
  counts[:fields] += names.size
  counts[:to_h_member] += 1 if names.include?(:to_h)
  counts[:to_h_method] += 1 if defined.include?(:to_h)
  counts[:initializer] += 1 if defined.include?(:initialize)
  counts[:reader] += 1 unless (defined & names).empty?
  counts[:plain] += 1 unless names.include?(:to_h) || defined.intersect?(names + %i[to_h initialize])
end
p counts
