# frozen_string_literal: true

require "prism"

def nodes(root)
  queue = [root]
  queue.each { |n| queue.concat(n.compact_child_nodes) }
  queue
end

def reads?(expr, name)
  expr.is_a?(Prism::LocalVariableReadNode) && expr.name == name && expr.depth.zero?
end

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  result = Prism.parse_file(path)
  raise path unless result.success?

  lines = File.readlines(path)
  nodes(result.value).grep(Prism::DefNode).each do |method|
    counts[:definitions] += 1
    next unless method.parameters && method.body.is_a?(Prism::StatementsNode)

    tail = method.body.body.last
    next unless tail.is_a?(Prism::LocalVariableReadNode) && tail.depth.zero?

    name = tail.name
    params = method.parameters.requireds + method.parameters.optionals
    param = params.find { |arg| arg.respond_to?(:name) && arg.name == name }
    next unless param

    counts[:tail] += 1
    parts = nodes(method.parameters) + nodes(method.body)
    next if parts.any? { |n| %i[def_node lambda_node rescue_node ensure_node class_node module_node singleton_class_node].include?(n.type) }
    next if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)_node/) && n.name == name }

    counts[:no_write] += 1
    exits = parts.grep(Prism::ReturnNode)
    next unless exits.all? { |n| n.arguments&.arguments&.one? && reads?(n.arguments.arguments.first, name) }

    calls = parts.grep(Prism::CallNode)
    counts[:same_read] += 1
    passed = calls.select do |call|
      call.arguments&.arguments&.any? { |arg| arg.is_a?(Prism::LocalVariableReadNode) && arg.name == name }
    end
    counts[:passed] += 1 unless passed.empty?
    counts[:passed_other_name] += 1 if passed.any? { |call| call.name != method.name }
    index = method.location.start_line - 2
    counts[:inline] += 1 if index >= 0 && lines[index].strip.start_with?("#:")
    counts[:optional] += 1 if param.is_a?(Prism::OptionalParameterNode)
    counts[:recursive_name] += 1 if calls.any? { |c| c.name == method.name }
    counts[:mutator_name] += 1 if calls.any? do |c|
      %i[<< []= add add? merge push concat].include?(c.name) &&
        c.receiver.is_a?(Prism::LocalVariableReadNode) && c.receiver.name == name
    end
  end
end
p counts
