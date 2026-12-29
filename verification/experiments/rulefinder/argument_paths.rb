# frozen_string_literal: true

require_relative "argument_rank"

class ArgumentPaths < ArgumentRank
  def initialize
    super
    @paths = Hash.new { |h, k| h[k] = [] }
    @top = Set.new
    @rhs = {}
  end

  def visit(n, owner = nil, method = nil)
    case n
    when Prism::DefNode
      if owner && n.name != :initialize
        id = [:r, owner, (n.receiver ? "self." : "") + n.name.to_s]
        body = n.body
        if body.is_a?(Prism::StatementsNode)
          @top.merge(body.body)
          tail = body.body.last
          @rhs[id] = tail.value if tail.is_a?(Prism::InstanceVariableWriteNode)
          @paths[id] << (body.breadth_first_search { _1.is_a?(Prism::ReturnNode) } ? :explicit : tail.type)
        else
          @paths[id] << body&.type
        end
      end
    when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
      if owner && method && !method.start_with?("self.")
        @paths[[:f, owner, n.name.to_s]] << if n.is_a?(Prism::InstanceVariableOrWriteNode)
          :conditional_or
        elsif @top.include?(n)
          :statement
        else
          :nested
        end
      end
    end
    super
  end

  def matches?(value, key)
    return false unless value.is_a?(Prism::CallNode) && value.name == key[1]
    inner = resolve(args(value).first)
    inner.is_a?(Prism::CallNode) && inner.name == key[0]
  end

  def classify(id, key)
    paths = @paths.fetch(id)
    if paths.size > 1
      return :multiple_matching if id.first == :f && single.fetch(id).all? { matches?(_1, key) }
      return :multiple
    end
    value = single.fetch(id).first
    if paths.first == :instance_variable_write_node
      return matches?(@rhs.fetch(id), key) ? :assignment_result : :other_assignment
    end
    return paths.first unless value.is_a?(Prism::CallNode) && value.name == key[1]
    inner = resolve(args(value).first)
    return :other_argument unless inner.is_a?(Prism::CallNode) && inner.name == key[0]
    id.first == :r ? :direct : paths.first
  end
end

if __FILE__ == $PROGRAM_NAME
  groups = Hash.new { |h, k| h[k] = Hash.new(0) }
  rank_slots(ARGV, graph_class: ArgumentPaths) do |graph, pool, unknown|
    graph.nested.each do |key, ids|
      next unless key.last == 0
      (ids & pool).each do |id|
        next if id.first == :p
        groups[key][[!!unknown, id.first, graph.classify(id, key)]] += 1
      end
    end
  end
  p groups.select { |_, counts| counts.values.sum >= 10 }.transform_keys { _1[1] }
end
