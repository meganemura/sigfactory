# frozen_string_literal: true

require_relative "slot_rank"

class LocalRank < SlotRank
  attr_reader :expanded

  def initialize
    super
    @source = {}
    @expanded = Hash.new { |h, k| h[k] = Set.new }
  end

  def visit(n, owner = nil, method = nil)
    index(n.body) if n.is_a?(Prism::DefNode) && n.body.is_a?(Prism::StatementsNode)
    super
  end

  def index(body)
    writes = Hash.new(0)
    walk(body) do |n|
      if n.type.to_s.match?(/\Alocal_variable_.*(write|target)_node\z/)
        writes[n.name] += 1
      end
    end
    env = {}
    body.body.each do |stmt|
      reads(stmt, env)
      if stmt.is_a?(Prism::LocalVariableWriteNode) && writes[stmt.name] == 1
        env[stmt.name] = stmt.value
      end
    end
  end

  def reads(n, env)
    case n
    when Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode,
         Prism::ModuleNode, Prism::SingletonClassNode
      return
    when Prism::LocalVariableReadNode
      @source[n] = env[n.name] if env.key?(n.name)
    end
    n.compact_child_nodes.each { reads(_1, env) }
  end

  def resolve(n)
    n = @source[n] while @source.key?(n)
    n
  end

  def flow(n, id)
    super
    node = resolve(n)
    while node.is_a?(Prism::CallNode)
      recv = resolve(node.receiver)
      break unless recv.is_a?(Prism::CallNode)
      @expanded[[recv.name, node.name]] << id
      node = recv
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  counts = Hash.new { |h, pair| h[pair] = [0, 0, 0, 0] }
  totals = Hash.new(0)
  rank_slots(ARGV, graph_class: LocalRank) do |graph, pool, unknown|
    offset = unknown ? 0 : 2
    old = Set.new
    added = Set.new
    (graph.edges.keys | graph.expanded.keys).each do |pair|
      base = graph.edges[pair] & pool
      diff = (graph.expanded[pair] & pool) - base
      old.merge(base)
      added.merge(diff)
      counts[pair][offset] += base.size
      counts[pair][offset + 1] += diff.size
    end
    totals[[offset, :added_pair_slots]] += added.size
    (added - old).each { |id| totals[[offset, id.first]] += 1 }
  end
  p totals
  changed = counts.values.select { |a,b,c,d| b+d > 0 }
  p [changed.size, changed.map(&:sum).max, changed.map { |a,b,c,d| b+d }.max]
  p counts.select { |_, xs| xs.sum >= 10 }
end
