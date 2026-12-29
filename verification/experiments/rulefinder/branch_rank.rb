# frozen_string_literal: true

require_relative "residual"

class BranchRank < Residual
  attr_reader :pairs, :exits

  def initialize
    super
    @pairs = Hash.new { |h, pair| h[pair] = Set.new }
    @exits = {}
  end

  def visit(n, owner = nil, method = nil)
    if owner && n.is_a?(Prism::DefNode) && n.body.is_a?(Prism::StatementsNode)
      tail = n.body.body.last
      if tail.is_a?(Prism::IfNode)
        name = (n.receiver ? "self." : "") + n.name.to_s
        @exits[[:r, owner, name]] = arms(tail).first
      end
    end
    super
  end

  def arms(node)
    alt = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
    abrupt = node.breadth_first_search { |q| %i[return_node break_node next_node redo_node retry_node].include?(q.type) }
    return [:transfer, nil] if abrupt
    return [:missing, nil] unless alt
    return [:elsif, nil] unless alt.is_a?(Prism::ElseNode)
    calls = [node.statements, alt.statements].map { |s| s&.body&.last }
    return [:noncall, nil] unless calls.all? { |q| q.is_a?(Prism::CallNode) && !q.attribute_write? }
    return [:safe, nil] if calls.any?(&:safe_navigation?)
    [:pair, calls.map(&:name).sort]
  end

  def flow(n, id)
    if n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode)
      _, pair = arms(n)
      @pairs[pair] << id if pair
    end
    super
  end
end

if __FILE__ == $PROGRAM_NAME
  forms = Hash.new(0)
  ranks = Hash.new { |h, k| h[k] = [0, 0] }
  totals = Hash.new(0)
  rank_slots(ARGV, graph_class: BranchRank) do |g, pool, unknown|
    rest = g.partition(pool).fetch(:residual)
    if unknown
      rest.each do |id|
        forms[g.exits.fetch(id)] += 1 if id.first == :r && g.form(id) == :if_node
      end
    end
    seen = Set.new
    g.pairs.each do |pair, slots|
      hits = slots & pool
      next if hits.empty?
      ranks[pair][unknown ? 0 : 1] += hits.size
      seen.merge(hits)
    end
    seen.each { |id| totals[[!!unknown, rest.include?(id), id.first]] += 1 }
  end
  p forms
  p totals
  p [ranks.size, ranks.values.map(&:sum).max, ranks.values.map(&:first).max]
  p ranks.select { |_, counts| counts.sum >= 10 }
end
