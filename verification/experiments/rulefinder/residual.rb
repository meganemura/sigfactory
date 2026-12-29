# frozen_string_literal: true

require_relative "argument_paths"

class Residual < ArgumentPaths
  def initialize
    super
    @bound = Set.new
    @uses = Hash.new { |h, k| h[k] = Set.new }
  end

  def bind
    super do |call, owner, id, expr|
      @bound << id
      yield call, owner, id, expr if block_given?
    end
  end

  def visit(n, owner = nil, method = nil)
    if owner && n.is_a?(Prism::DefNode) && n.parameters && n.body
      name = (n.receiver ? "self." : "") + n.name.to_s
      walk(n.body) do |call|
        next unless call.is_a?(Prism::CallNode)
        recv = call.receiver
        next unless recv.is_a?(Prism::LocalVariableReadNode)
        @uses[[:p, owner, name, recv.name.to_s]] << call.name
      end
    end
    super
  end

  def form(id)
    if id.first == :p
      return [@bound.include?(id) ? :bound : :unbound, @uses[id].size.clamp(0, 2)]
    end
    paths = @paths.fetch(id)
    return :multiple unless paths.one?
    return paths.first if id.first == :r && paths.first != :call_node
    value = single.fetch(id).first
    return value&.type unless value.is_a?(Prism::CallNode)
    return :block_call if value.block
    value.receiver ? :receiver_call : :implicit_call
  end

  def partition(pool)
    unseen = pool.dup
    buckets = {}
    [edges, expanded, nested].each_with_index do |index, i|
      covered = index.values.reduce(Set.new, :merge) & unseen
      buckets[i] = covered
      unseen.subtract(covered)
    end
    buckets[:residual] = unseen
    raise unless buckets.values.sum(&:size) == pool.size
    buckets
  end
end

if __FILE__ == $PROGRAM_NAME
  stages = Hash.new(0)
  forms = Hash.new(0)
  rank_slots(ARGV, graph_class: Residual) do |graph, pool, unknown|
    graph.partition(pool).each do |stage, ids|
      ids.each do |id|
        stages[[!!unknown, stage, id.first]] += 1
        forms[[id.first, graph.form(id)]] += 1 if unknown && stage == :residual
      end
    end
  end
  p stages
  p forms.sort_by { |_, count| -count }
end
