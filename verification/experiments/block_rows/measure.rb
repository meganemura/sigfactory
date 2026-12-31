# frozen_string_literal: true

require "prism"
require "rbs"

ITERATORS = %i[each map filter_map flat_map select reject any? all? none? find to_h].freeze

def annotated_input(receiver, parents, lines)
  return unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.depth.zero?

  method = parents[receiver]
  method = parents[method] while method && !method.is_a?(Prism::DefNode)
  return unless method&.parameters && method.location.start_line > 1

  index = method.parameters.requireds.index { |arg| arg.respond_to?(:name) && arg.name == receiver.name }
  return unless index

  line = lines.fetch(method.location.start_line - 2).strip
  return unless line.start_with?("#:")

  type = RBS::Parser.parse_method_type(line.delete_prefix("#:"))
  type.type.required_positionals[index]&.type
end

counts = Hash.new(0)
%i[write_before index_write mutator].each { |key| counts[key] = 0 }
Dir["lib/**/*.rb"].sort.each do |path|
  lines = File.readlines(path)
  tree = Prism.parse_file(path)
  raise path unless tree.success?

  parents = {}.compare_by_identity
  nodes = [tree.value]
  nodes.each do |node|
    node.compact_child_nodes.each do |child|
      parents[child] = node
      nodes << child
    end
    next unless node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode)

    params = node.block.parameters
    next unless params.is_a?(Prism::BlockParametersNode)

    list = params.parameters
    next unless list && list.requireds.size >= 2

    counts[:multiple] += 1
    width = list.requireds.size
    next unless list.requireds.all? { |arg| arg.is_a?(Prism::RequiredParameterNode) }
    next unless list.compact_child_nodes.size == width

    counts[:plain] += 1
    next unless ITERATORS.include?(node.name)

    counts[:iterators] += 1
    receiver = node.receiver
    if receiver.is_a?(Prism::ArrayNode) && !receiver.elements.empty?
      exact = receiver.elements.all? do |row|
        row.is_a?(Prism::ArrayNode) && row.elements.size == width &&
          row.elements.none? { |item| item.is_a?(Prism::SplatNode) }
      end
      counts[:literal_exact] += 1 if exact
    end

    type = annotated_input(receiver, parents, lines)
    next unless type.is_a?(RBS::Types::ClassInstance)

    case type.name.to_s
    when "Hash"
      counts[:hash_input] += 1
      counts[:pair_width] += 1 if width == 2
    when "Array"
      counts[:array_input] += 1
      tuple = type.args.first
      next unless tuple.is_a?(RBS::Types::Tuple)

      counts[:tuple_input] += 1
      method = parents[receiver]
      method = parents[method] until method.is_a?(Prism::DefNode)
      parts = [method.parameters, method.body]
      parts.each { |part| parts.concat(part.compact_child_nodes) }
      reads = parts.grep(Prism::LocalVariableReadNode).select { |r| r.name == receiver.name }
      writes = parts.select do |part|
        part.type.to_s.match?(/local_variable_.*(write|target)_node/) && part.name == receiver.name
      end
      counts[:local_write] += 1 unless writes.empty?
      counts[:sole_read] += 1 if reads.one? && writes.empty?
      counts[:write_before] += 1 if writes.any? { |w| w.location.end_offset <= receiver.location.start_offset }
      counts[:passed] += 1 if parts.grep(Prism::ArgumentsNode).any? do |args|
        args.arguments.any? { |arg| reads.include?(arg) }
      end
      counts[:index_write] += 1 if parts.any? do |part|
        %i[index_or_write_node index_and_write_node index_operator_write_node index_target_node].include?(part.type) &&
          reads.include?(part.receiver)
      end
      counts[:mutator] += 1 if parts.grep(Prism::CallNode).any? do |call|
        reads.include?(call.receiver) && (%i[<< []= push append unshift prepend replace insert concat fill].include?(call.name) ||
          call.name.to_s.end_with?("!"))
      end
      counts[:tuple_exact] += 1 if tuple.types.size == width
    end
  end
end
p counts
