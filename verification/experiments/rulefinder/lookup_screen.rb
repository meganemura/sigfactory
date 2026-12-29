# frozen_string_literal: true

require_relative "constructor_rank"

class LookupScreen < ConstructorRank
  PAIR = %i[params []].freeze
  def initialize
    super
    @witnesses = Hash.new { |h, id| h[id] = Set.new }
    @checks = {}
  end

  def visit(n, owner = nil, method = nil)
    if n.is_a?(Prism::DefNode) && n.body
      reads = []
      checks = []
      walk(n.body) do |q|
        next unless q.is_a?(Prism::CallNode)
        reads << q if q.name == :[]
        checks << q if %i[is_a? kind_of? instance_of? ===].include?(q.name)
      end
      reads.each { |read| @checks[read] = checks }
    end
    super
  end

  def trace(id, value)
    outer = resolve(value)
    node = outer
    while node.is_a?(Prism::CallNode)
      recv = resolve(node.receiver)
      break unless recv.is_a?(Prism::CallNode)
      @witnesses[id] << [node, node == outer] if [recv.name, node.name] == PAIR
      node = recv
    end
  end

  def flow(n, id)
    super
    trace(id, n)
  end

  def literal(read)
    key = args(read).first
    key.unescaped if args(read).one? && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))
  end

  def checked?(read)
    @checks.fetch(read, []).any? do |q|
      value, type = q.name == :=== ? [args(q).first, q.receiver] : [q.receiver, args(q).first]
      next unless type && %w[String Integer Float Symbol TrueClass FalseClass].include?(type.slice.delete_prefix("::"))
      expr = resolve(value)
      expr == read || (literal(read) && expr.is_a?(Prism::CallNode) && expr.name == :[] &&
        expr.receiver.is_a?(Prism::CallNode) && expr.receiver.name == :params && literal(expr) == literal(read))
    end
  end

  def summary(pool)
    _, extra = destinations(pool) { |targets, node| targets.each { |id| trace(id, node) } }
    ids = ((edges[PAIR] | expanded[PAIR]) & pool) | extra[PAIR]
    ids.map do |id|
      rows = @witnesses.fetch(id)
      [rows.any?(&:last), rows.all? { |read, _| literal(read) },
       rows.any? { |read, _| checked?(read) }, rows.any? { |read, _| @checks.fetch(read, []).any? }]
    end.tally
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  rank_slots(ARGV, graph_class: LookupScreen) do |graph, pool, unknown|
    graph.summary(pool).each { |k, count| totals[[!!unknown, *k]] += count }
  end
  p totals
end
