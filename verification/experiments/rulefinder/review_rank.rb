# frozen_string_literal: true

require_relative "align_results"
class WideScreen < Residual
  def wide(pool)
    sites = ResultSites.new
    counts = Hash.new(0)
    @wide.each do |id, bodies|
      next unless pool.include?(id)
      keys = Set.new
      bodies.each do |body|
        calls = []
        sites.collect(body, calls)
        keys.merge(sites.adjacent(calls))
      end
      keys.each { counts[_1] += 1 }
    end
    counts
  end

  def visit(n, owner = nil, method = nil)
    @wide ||= Hash.new { |h, k| h[k] = [] }
    if owner && n.is_a?(Prism::DefNode)
      name = (n.receiver ? "self." : "") + n.name.to_s
      @wide[[:r, owner, name]] << n.body
    end
    super
  end
end

def ancestry(node, target)
  return [] if node == target
  node.compact_child_nodes.each do |child|
    path = ancestry(child, target)
    return [node.type, *path] if path
  end
  nil
end

def source_counts(graph, pool)
  returns = pool.select { _1.first == :r }.to_set
  counts = Hash.new(0)
  graph.expanded.each do |pair, slots|
    counts[[*pair, :receiver]] = (slots & returns).size
  end
  graph.nested.each do |key, slots|
    counts[key] = (slots & returns).size if key.last.is_a?(Integer)
  end
  counts
end

if __FILE__ == $PROGRAM_NAME
  sites = Hash.new { |h, k| h[k] = ResultSites.new }
  files(ARGV.first) { |file, src, app| sites[app].index(file, src) if file.start_with?("app/", "lib/") }
  matched = Hash.new(0)
  extra = Hash.new(0)
  wide = Hash.new(0)
  paths = Hash.new(0)
  rank_slots(ARGV, graph_class: WideScreen) do |g, pool, unknown, app|
    unless unknown
      source_counts(g, pool).each { |key, count| extra[key] += count }
      g.wide(pool).each { |key, count| wide[key] += count }
      next
    end
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    residual = g.partition(pool).fetch(:residual)
    pool.each do |id|
      reasons = rows.fetch(id)
      next unless id.first == :r && reasons.all? { diagnostic(_1) == :result }
      path = nil
      state, pairs = sites[app].align(id.last, reasons) { |body, hit| path = ancestry(body, hit) }
      next unless state == :adjacent
      paths[path] += 1 if residual.include?(id)
      pairs.each { matched[_1] += 1 }
    end
  end
  p paths
  ranks = matched.keys.map { |k| [matched[k], extra[k]] }
  p [ranks.size, ranks.count { _1.last.positive? }, ranks.sort_by(&:sum).reverse.take(10)]
  p matched.select { |k, v| v + extra[k] >= 10 }
  p matched.keys.map { |k| [matched[k], wide[k]] }.sort_by(&:sum).reverse.take(5)
end
