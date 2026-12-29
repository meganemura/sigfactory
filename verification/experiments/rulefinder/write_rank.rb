# frozen_string_literal: true

require_relative "review_rank"

class WriteSites < ResultSites
  def initialize
    super
    @writes = Hash.new { |h, k| h[k] = [] }
  end

  def index(file, src)
    parsed = Prism.parse(src)
    raise unless parsed.success?
    walk(parsed.value) do |n|
      next unless n.is_a?(Prism::InstanceVariableWriteNode) || n.is_a?(Prism::InstanceVariableOrWriteNode)
      @writes[[file, n.location.start_line, n.name.to_s]] << n.value
    end
  end

  def locate(field, reasons)
    return [:multiple, []] unless reasons.uniq.one?
    m = reasons.first.match(/\Athe value written at (.+?):(\d+) is untyped \(first unknown: `(.*)`\), so/m)
    return [:format, []] unless m
    values = @writes[[m[1], m[2].to_i, field]]
    return [:write, []] unless values.one?
    nodes = []
    walk(values.first) do |n|
      next if n.is_a?(Prism::ArgumentsNode) || n.is_a?(Prism::StatementsNode)
      text = n.slice.gsub(/\s*\n\s*(?=[.&])/, "").gsub(/\s*\n\s*/, " ")
      nodes << n if text == m[3]
    end
    return [:unmatched, []] if nodes.empty?
    return [:ambiguous, []] unless nodes.one?
    hit = nodes.first
    return [hit.type, []] unless hit.is_a?(Prism::CallNode)
    calls = []
    collect(values.first, calls)
    keys = adjacent(calls, hit)
    yield values.first, hit, calls if block_given?
    [keys.empty? ? :isolated : :adjacent, keys]
  end
end

class SpanScreen < WideScreen
  def paths(pool)
    counts = Hash.new(0)
    @wide.each do |id, bodies|
      next unless pool.include?(id)
      kinds = Set.new
      bodies.compact.each do |body|
        calls = []
        ResultSites.new.collect(body, calls)
        calls.each do |n|
          next unless n.name == :span && n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :tag
          parent = calls.find { |q| args(q).include?(n) }
          block = ancestry(body, n).include?(:block_node)
          kinds << [body.is_a?(Prism::StatementsNode) && body.body.last == n, block, parent&.name]
        end
      end
      counts[kinds.to_a] += 1 unless kinds.empty?
    end
    counts
  end
end

if __FILE__ == $PROGRAM_NAME
  sites = Hash.new { |h, k| h[k] = WriteSites.new }
  files(ARGV.first) { |f, s, a| sites[a].index(f, s) if f.start_with?("app/", "lib/") }
  totals = Hash.new(0)
  ranks = Hash.new(0)
  rank_slots(ARGV, graph_class: SpanScreen) do |g, pool, unknown, app|
    unless unknown
      p g.paths(pool)
      next
    end
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    pool.each do |id|
      reasons = rows.fetch(id)
      next unless id.first == :f && reasons.all? { diagnostic(_1) == :first_write }
      kind, pairs = sites[app].locate(id.last, reasons)
      totals[kind] += 1
      pairs.each { ranks[_1] += 1 }
    end
  end
  p totals
  p [ranks.size, ranks.values.tally, ranks.select { |_, v| v >= 10 }]
end
