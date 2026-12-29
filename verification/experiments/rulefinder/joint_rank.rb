# frozen_string_literal: true

require_relative "extra_actual"
require_relative "write_rank"

class JointRank
  def initialize
    @rows = Hash.new { |h, pair| h[pair] = {} }
  end

  def add(app, id, keys, kind)
    keys.each { |key| @rows[key][[app, id]] = kind }
  end

  def counts
    @rows.transform_values { |slots| slots.values.tally }
  end

  def actual(g, app, id, reasons)
    template = reasons.first.match?(/\.erb:\d+ is untyped/)
    inspect = lambda do |expr, calls|
      sites = ResultSites.new
      root = sites.adjacent(calls, expr)
      stable = sites.adjacent(calls) { |inner, outer| !inner.variable_call? && !outer.variable_call? }
      sites.adjacent(calls).each do |key|
        kind = if template && !stable.include?(key)
          :template_uncertain
        elsif root.include?(key)
          :actual_root
        else
          :actual_nested
        end
        add(app, id, [key], kind)
      end
    end
    g.align(id, reasons, inspect_actual: inspect)
  end
end

def joint_rank(argv)
  results = Hash.new { |h, k| h[k] = ResultSites.new }
  writes = Hash.new { |h, k| h[k] = WriteSites.new }
  files(argv.first) do |file, src, app|
    next unless file.start_with?("app/", "lib/")
    results[app].index(file, src)
    writes[app].index(file, src)
  end
  rank = JointRank.new
  extras = Hash.new(0)
  rank_slots(argv, graph_class: ExtraActual) do |g, pool, unknown, app|
    unless unknown
      yield g, pool, nil, nil, nil if block_given?
      g.expanded.each { |key, ids| extras[[*key, :receiver]] += (ids & pool).size }
      g.nested.each { |key, ids| extras[key] += (ids & pool).size }
      next
    end
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(argv[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    paths = pool.filter_map { |id| rows.fetch(id).first[/\Athe value passed at (.+?):\d+ is untyped/, 1] if id.first == :p }
    g.load_extra(argv.first, app, paths)
    yield g, pool, rows, writes[app], rank if block_given?
    pool.each do |id|
      reasons = rows.fetch(id)
      case [id.first, reasons.map { diagnostic(_1) }.uniq]
      when [:r, [:result]]
        rank.add(app, id, results[app].align(id.last, reasons).last, :result)
      when [:f, [:first_write]]
        rank.add(app, id, writes[app].locate(id.last, reasons).last, :write)
      when [:p, [:passed]]
        rank.actual(g, app, id, reasons)
      end
    end
  end
  return rank, extras
end

if __FILE__ == $PROGRAM_NAME
  rank, extras = joint_rank(ARGV)
  counts = rank.counts
  p [counts.size, counts.values.map { _1.values.sum }.tally]
  p counts.values.flat_map { |v| v.flat_map { |k,n| [k] * n } }.tally
  p counts.filter_map { |k,v| [k, v, extras[k]] if v.values.sum + extras[k] >= 8 }.sort_by { |_, v, n| -(v.values.sum + n) }
end
