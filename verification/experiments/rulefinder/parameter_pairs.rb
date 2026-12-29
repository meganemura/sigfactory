# frozen_string_literal: true

require_relative "residual"

class ParameterPairs < Residual
  def initialize
    super
    @incoming = Hash.new { |h, id| h[id] = Set.new }
    @operations = Hash.new { |h, id| h[id] = Set.new }
    @live = Set.new
  end

  def flow(n, id)
    super
    value = resolve(n)
    @live << value if value.is_a?(Prism::CallNode)
  end

  def visit(n, owner = nil, method = nil)
    if owner && n.is_a?(Prism::DefNode) && n.parameters && n.body
      name = (n.receiver ? "self." : "") + n.name.to_s
      writes = Set.new
      walk(n.body) do |q|
        writes << q.name if q.type.to_s.match?(/\Alocal_variable_.*(write|target)_node\z/)
      end
      collect(n.body, owner, name, writes)
    end
    super
  end

  def collect(n, owner, name, writes)
    case n
    when Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode,
         Prism::ModuleNode, Prism::SingletonClassNode
      return
    when Prism::CallNode
      recv = n.receiver
      if recv.is_a?(Prism::LocalVariableReadNode) && recv.depth.zero? &&
          !writes.include?(recv.name) && !n.attribute_write?
        @operations[[:p, owner, name, recv.name.to_s]] << n
      end
    end
    n.compact_child_nodes.each { collect(_1, owner, name, writes) }
  end

  def bind
    super do |call, _, id, expr|
      next if args(call).any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      pos = args(call).index(expr)
      unless pos
        kw = args(call).last
        next unless kw.is_a?(Prism::KeywordHashNode)
        next unless kw.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
        names = kw.elements.map { _1.key.unescaped }
        next unless names.uniq == names
        pos = id.last
      end
      producer = resolve(expr)
      next unless producer.is_a?(Prism::CallNode) && !producer.attribute_write?
      @incoming[id] << [producer.name, pos]
    end
  end

  def pairs(id, live: true)
    name = id[2].delete_prefix("self.").to_sym
    return [] unless defs[name].count { |key, _| key == [:r, id[1], id[2]] } == 1
    ops = @operations[id]
    ops = ops & @live if live
    @incoming[id].to_a.product(ops.to_a).map { |(src, pos), op| [src, op.name, pos] }.uniq
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  ranks = Hash.new { |h, k| h[k] = [0, 0] }
  rank_slots(ARGV, graph_class: ParameterPairs) do |g, pool, unknown|
    residual = g.partition(pool).fetch(:residual)
    pool.each do |id|
      next unless id.first == :p
      group = [!!unknown, residual.include?(id)]
      next if g.pairs(id, live: false).empty?
      totals[group + [:raw]] += 1
      pairs = g.pairs(id)
      next if pairs.empty?
      totals[group + [:live]] += 1
      pairs.each { |key| ranks[key][unknown ? 0 : 1] += 1 }
    end
  end
  p totals
  p [ranks.size, ranks.values.map(&:sum).max, ranks.values.map(&:first).max]
  p ranks.select { |_, v| v.sum >= 10 }
end
