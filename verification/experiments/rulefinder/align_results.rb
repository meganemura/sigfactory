# frozen_string_literal: true

require_relative "diagnostic_rank"

class ResultSites
  def initialize
    @defs = Hash.new { |h, k| h[k] = [] }
  end

  def index(file, src)
    parsed = Prism.parse(src)
    raise unless parsed.success?
    walk(parsed.value) do |n|
      next unless n.is_a?(Prism::DefNode)
      @defs[[file, n.location.start_line, (n.receiver ? "self." : "") + n.name.to_s]] << n
    end
  end

  def collect(node, calls)
    return if !node || node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
    calls << node if node.is_a?(Prism::CallNode)
    node.compact_child_nodes.each { collect(_1, calls) }
  end

  def align(method, reasons)
    return [:conflict, []] unless reasons.uniq.one?
    m = reasons.first.match(/because the result of `([^`]+)` on line (\d+) is untyped \(the def at (.+?):(\d+)\)/)
    return [:format, []] unless m
    defs = @defs[[m[3], m[4].to_i, method]]
    return [:definition, []] unless defs.one?
    calls = []
    collect(defs.first.body, calls)
    hits = calls.select { |q| q.name.to_s == m[1] && q.location.start_line == m[2].to_i }
    return [:unmatched, []] if hits.empty?
    return [:ambiguous, []] unless hits.one?
    hit = hits.first
    yield defs.first.body, hit if block_given?
    keys = adjacent(calls, hit)
    [keys.empty? ? :isolated : :adjacent, keys]
  end

  def adjacent(calls, hit = nil)
    keys = Set.new
    calls.each do |outer|
      next if outer.attribute_write?
      inputs = [[outer.receiver, :receiver]]
      args(outer).each_with_index do |arg, i|
        break if arg.is_a?(Prism::SplatNode) || arg.is_a?(Prism::ForwardingArgumentsNode)
        inputs << [arg, i]
      end
      inputs.each do |inner, position|
        next unless inner.is_a?(Prism::CallNode) && !inner.attribute_write?
        next if hit && inner != hit && outer != hit
        next if block_given? && !yield(inner, outer)
        keys << [inner.name, outer.name, position]
      end
    end
    keys
  end
end

if __FILE__ == $PROGRAM_NAME
  sites = Hash.new { |h, k| h[k] = ResultSites.new }
  files(ARGV.first) { |file, src, app| sites[app].index(file, src) if file.start_with?("app/", "lib/") }
  totals = Hash.new(0)
  counts = Hash.new(0)
  rank_slots(ARGV, graph_class: Residual) do |g, pool, unknown, app|
    next unless unknown
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    residual = g.partition(pool).fetch(:residual)
    pool.each do |id|
      reasons = rows.fetch(id)
      next unless id.first == :r && reasons.all? { diagnostic(_1) == :result }
      state, pairs = sites[app].align(id.last, reasons)
      totals[[residual.include?(id), state]] += 1
      pairs.each { counts[_1] += 1 }
    end
  end
  p totals
  p [counts.size, counts.values.tally, counts.select { |_, n| n >= 10 }]
end
