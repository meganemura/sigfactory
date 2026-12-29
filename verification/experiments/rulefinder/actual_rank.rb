# frozen_string_literal: true

require_relative "align_results"

class ActualRank < Residual
  attr_writer :source_file

  def initialize
    super
    @by_line = Hash.new { |h, k| h[k] = [] }
    @by_name = Hash.new(0)
    @files = Set.new
    @lines = Set.new
    @methods = Set.new
  end

  def visit(n, owner = nil, method = nil)
    if n.is_a?(Prism::CallNode)
      @files << @source_file
      @lines << [@source_file, n.location.start_line]
      @methods << [@source_file, n.name]
      @by_line[[@source_file, n.location.start_line, n.name]] << n
      @by_name[n.name] += 1
    end
    super
  end

  def actual(params, call, name)
    values = args(call)
    return if values.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
    if params.keywords.any? { _1.name.to_s == name }
      kw = values.last
      return unless kw.is_a?(Prism::KeywordHashNode)
      return unless kw.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
      matches = kw.elements.select { _1.key.unescaped == name }
      return matches.first.value if matches.one?
      return
    end
    return unless params.posts.empty?
    i = (params.requireds + params.optionals).index { _1.respond_to?(:name) && _1.name.to_s == name }
    values[i] if i && !values[i].is_a?(Prism::KeywordHashNode)
  end

  def align(id, reasons, inspect_actual: nil)
    return [:conflict, false, []] unless reasons.uniq.one?
    m = reasons.first.match(/\Athe value passed at (.+?):(\d+) is untyped/)
    return [:format, false, []] unless m
    name = id[2].delete_prefix("self.").to_sym
    defs_here = defs[name].select { |key, _| key == [:r, id[1], id[2]] }
    return [:definition, false, []] unless defs_here.one? && defs_here.first.last
    op = name == :initialize ? :new : name
    hits = @by_line[[m[1], m[2].to_i, op]]
    if hits.empty?
      yield [@files.include?(m[1]), @lines.include?([m[1], m[2].to_i]), @methods.include?([m[1], op]), op == :new] if block_given?
      return [:no_call, false, []]
    end
    return [:ambiguous, false, []] unless hits.one?
    call = hits.first
    narrowed = @by_name[op] > 1
    expr = actual(defs_here.first.last, call, id.last)
    return [:binding, narrowed, []] unless expr
    calls = []
    sites = ResultSites.new
    sites.collect(resolve(expr), calls)
    inspect_actual&.call(resolve(expr), calls)
    [expr.type, narrowed, sites.adjacent(calls)]
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  misses = Hash.new(0)
  ranks = Hash.new(0)
  rank_slots(ARGV, graph_class: ActualRank) do |g, pool, unknown, app|
    next unless unknown
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    pool.each do |id|
      next unless id.first == :p && rows.fetch(id).all? { diagnostic(_1) == :passed }
      kind, narrowed, keys = g.align(id, rows[id]) { |why| misses[why] += 1 }
      totals[[kind, narrowed, keys.any?]] += 1
      keys.each { ranks[_1] += 1 }
    end
  end
  p misses
  p totals
  p [ranks.size, ranks.values.tally, ranks.select { |_, n| n >= 10 }]
end
