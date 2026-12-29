# frozen_string_literal: true

require_relative "reach"
require_relative "product_slots"
require "json"
require "set"

# Private baseline, never persisted by this scanner.
def inventory(file)
  File.foreach(file).filter_map do |line|
    row = JSON.parse(line)
    next if row["library"]
    owner = row.fetch("owner").delete_prefix("::")
    id = case row.fetch("subject")
    when /\Amethod (\S+)\z/ then [:r, owner, $1]
    when /\Aparameter (\S+) of method (\S+)\z/ then [:p, owner, $2, $1]
    when /\Ainstance variable (@\w+)\z/ then [:f, owner, $1]
    end
    yield id, row if id && block_given?
    id
  end.to_set
end

class SlotRank
  attr_reader :calls, :defs, :slots, :edges, :direct, :single
  def initialize
    @slots = Set.new
    @single = Hash.new { |h, k| h[k] = [] }
    @edges = Hash.new { |h, k| h[k] = Set.new }
    @direct = Hash.new { |h, k| h[k] = Set.new }
    @defs = Hash.new { |h, k| h[k] = [] }
    @calls = []
  end

  def visit(n, owner = nil, method = nil)
    case n
    when Prism::ClassNode, Prism::ModuleNode
      name = n.constant_path.slice
      owner = name.include?("::") ? name.delete_prefix("::") : [owner, name].compact.join("::")
      method = nil
    when Prism::SingletonClassNode
      return
    when Prism::DefNode
      return unless owner
      method = (n.receiver ? "self." : "") + n.name.to_s
      id = [:r, owner, method]
      @defs[n.name] << [id, n.parameters]
      unless method == "initialize"
        @slots << id
        flow(n.body, id)
        leaf = n.body.body.last if n.body.is_a?(Prism::StatementsNode)
        early = false
        walk(n.body) { |q| early = true if q.is_a?(Prism::ReturnNode) } if n.body
        @single[id] << (!early && leaf.is_a?(Prism::CallNode) ? leaf : nil)
      end
      if n.parameters
        n.parameters.compact_child_nodes.each do |par|
          @slots << [:p, owner, method, par.name.to_s] if par.respond_to?(:name) && par.name
        end
      end
    when Prism::ReturnNode
      flow(n.arguments, [:r, owner, method]) if method && method != "initialize"
    when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
      if owner && method && !method.start_with?("self.")
        id = [:f, owner, n.name.to_s]
        @slots << id
        flow(n.value, id)
        @single[id] << n.value
      end
    when Prism::CallNode
      @calls << [n, owner]
    end
    n.compact_child_nodes.each { visit(_1, owner, method) }
  end

  def flow(n, id)
    case n
    when Prism::StatementsNode then flow(n.body.last, id)
    when Prism::ArgumentsNode then flow(n.arguments.first, id) if n.arguments.one?
    when Prism::IfNode, Prism::UnlessNode
      flow(n.statements, id)
      flow(n.is_a?(Prism::IfNode) ? n.subsequent : n.else_clause, id)
    when Prism::ElseNode then flow(n.statements, id)
    when Prism::BeginNode then flow(n.else_clause || n.statements, id)
    when Prism::ParenthesesNode then flow(n.body, id)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then flow(n.value, id)
    when Prism::AndNode, Prism::OrNode
      flow(n.left, id)
      flow(n.right, id)
    when Prism::CallNode
      if n.receiver.is_a?(Prism::CallNode)
        key = [n.receiver.name, n.name]
        @edges[key] << id
        @direct[key] << id
      end
      r = n.receiver
      while r.is_a?(Prism::CallNode) && r.receiver.is_a?(Prism::CallNode)
        @edges[[r.receiver.name, r.name]] << id
        r = r.receiver
      end
    end
  end

  def bind
    @calls.each do |n, owner|
      @defs[n.name].each do |id, params|
        next unless params
        next if !n.receiver && owner != id[1]
        params.requireds.zip(args(n)).each do |par, expr|
          next unless par.respond_to?(:name) && expr && !expr.is_a?(Prism::KeywordHashNode)
          yield n, owner, [:p, id[1], id[2], par.name.to_s], expr if block_given?
          flow(expr, [:p, id[1], id[2], par.name.to_s])
        end
        kw = args(n).last
        next unless kw.is_a?(Prism::KeywordHashNode)
        kw.elements.each do |e|
          next unless e.is_a?(Prism::AssocNode) && e.key.is_a?(Prism::SymbolNode)
          next unless params.keywords.any? { _1.name.to_s == e.key.unescaped }
          yield n, owner, [:p, id[1], id[2], e.key.unescaped], e.value if block_given?
          flow(e.value, [:p, id[1], id[2], e.key.unescaped])
        end
      end
    end
  end
end

def rank_slots(argv, graph_class: SlotRank)
  apps = Hash.new { |h, name| h[name] = graph_class.new }
  files(argv.fetch(0)) do |f, src, name|
    next unless f.start_with?("app/", "lib/")
    parsed = Prism.parse(src)
    raise unless parsed.success?
    apps[name].source_file = f if apps[name].respond_to?(:source_file=)
    apps[name].visit(parsed.value)
  end
  buckets = Hash.new { |h, k| h[k] = Hash.new(0) }
  totals = Hash.new(0)
  apps.each do |app, graph|
    graph.bind
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }[app]
    code = nil if app == "campfire" && !File.exist?(File.join(argv.fetch(1), "cf.zip"))
    pool = graph.slots
    if code
      pool &= inventory(File.join(argv.fetch(1), "#{code}.jsonl"))
      product = ProductSlots.new
      unknown = product.load_zip(File.join(argv.fetch(1), "#{code}.zip"))
      pool -= product.typed
    end
    yield graph, pool, (code ? unknown : nil), app if block_given?
    key = code ? :matched : :uncompared
    pool.each { |s| totals[[key,s.first]] += 1 }
    graph.single.each do |id, leaves|
      next unless pool.include?(id) && leaves.one?
      n = leaves.first
      next unless n.is_a?(Prism::CallNode) && n.receiver.is_a?(Prism::CallNode)
      pair = [n.receiver.name, n.name]
      buckets[pair][:unique_leaf] += 1 if code
    end
    graph.edges.each do |pair, targets|
      (targets & pool).each do |slot|
        buckets[pair][key] += 1
        buckets[pair][slot.first] += 1 if code
      end
      buckets[pair][:direct] += (graph.direct[pair] & pool).size if code
    end
  end
  p totals
  p buckets.sort_by { |pair, b| [-b[:matched]-b[:uncompared],pair] }.take(20)
end
rank_slots(ARGV) if __FILE__ == $PROGRAM_NAME
