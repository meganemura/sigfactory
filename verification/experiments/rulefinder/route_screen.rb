# frozen_string_literal: true

require_relative "lookup_screen"

class RouteHints
  def initialize(text)
    @paths = Hash.new { |h, k| h[k] = [] }
    parsed = Prism.parse(text)
    raise unless parsed.success?
    scan(parsed.value, [], [])
  end

  def literal(n)
    n.unescaped if n.is_a?(Prism::SymbolNode) || n.is_a?(Prism::StringNode)
  end

  def scan(n, scope, inherited)
    if n.is_a?(Prism::CallNode)
      opts = {}
      kw = args(n).last
      if kw.is_a?(Prism::KeywordHashNode)
        kw.elements.grep(Prism::AssocNode).each { |e| opts[literal(e.key)] = e.value }
      end
      path = literal(args(n).first)
      if path && n.name == :namespace
        scope = scope + [path]
      elsif path && n.name == :resources
        name = literal(opts["controller"]) || path
        key = literal(opts["param"]) || "id"
        actions = %w[show edit update destroy index new create]
        %w[only except].each do |kind|
          next unless (option = opts[kind])
          values = option.is_a?(Prism::ArrayNode) ? option.elements.map { literal(_1) } : [literal(option)]
          actions = kind == "only" ? actions & values : actions - values
        end
        actions.each do |action|
          member = %w[show edit update destroy].include?(action)
          @paths[[(scope + [name]).join("/"), action]] << (member ? inherited + [key] : inherited)
        end
        inherited = inherited + [path.delete_suffix("s") + "_" + key]
      elsif path && %i[get put patch delete post match].include?(n.name)
        target = literal(opts["to"])
        if target&.include?("#")
          owner, action = target.split("#", 2)
          @paths[[(scope + [owner]).join("/"), action]] << inherited + path.scan(/:(\w+)/).flatten
        end
      end
    end
    n.compact_child_nodes.each { scan(_1, scope, inherited) }
  end

  def match(owner, action, key)
    return :unmapped unless owner&.end_with?("Controller")
    path = owner.delete_suffix("Controller").gsub("::", "/").gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
    routes = @paths[[path, action]]
    return :unmapped if routes.empty?
    routes.any? { _1.include?(key) } ? :possible : :other_key
  end
end

class RouteScreen < LookupScreen
  def initialize
    super
    @contexts = {}
  end

  def visit(n, owner = nil, method = nil)
    @contexts[n] = [owner, method] if n.is_a?(Prism::CallNode) && n.name == :[]
    super
  end

  def audit(pool, routes)
    summary(pool)
    @witnesses.filter_map do |id, rows|
      next unless pool.include?(id)
      states = rows.map { |read, _| routes.match(*@contexts.fetch(read, [nil, nil]), literal(read)) }
      %i[possible other_key unmapped].find { states.include?(_1) }
    end.tally
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  rank_slots(ARGV, graph_class: RouteScreen) do |graph, pool, unknown, app|
    sha = git("rev-parse", "HEAD:verification/targets/#{app}").strip
    routes = RouteHints.new(git("-C", File.join(ARGV.first, app), "show", "#{sha}:config/routes.rb"))
    graph.audit(pool, routes).each { |kind, count| totals[[!!unknown, kind]] += count }
  end
  p totals
end
