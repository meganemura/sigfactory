# frozen_string_literal: true

require_relative "read_sites"

class SourceDomains < ReadSites
  Marker = Data.define(:source)
  SHAPES = { array_node: "::Array", hash_node: "::Hash", float_node: "::Float",
             interpolated_string_node: "::String", regular_expression_node: "::Regexp" }.freeze

  def initialize(body, &domain)
    super(body, :predicates)
    @domain_at = domain
    @sources = {}.compare_by_identity
  end

  def opaque_paths(node, env)
    @visited[node] = true if @visited
    values = @sources[node] ||= @domain_at.call(node)
    raise if values.empty?
    return values.map { [_1, env] } unless @compress
    labels = values & FALSEY
    labels << Marker.new(node) unless (values - FALSEY).empty?
    labels.map { [_1, env] }
  end

  def expansion(pool: false)
    @compress = true
    @visited = {}.compare_by_identity
    raw = outputs
    sources = pool == :visited ? @visited.keys.flat_map { @sources.fetch(_1) } : @sources.values.flatten
    raw.flat_map do |value|
      next [value] unless value.is_a?(Marker)
      (pool ? sources : @sources.fetch(value.source)) - FALSEY
    end.uniq.sort
  ensure
    @compress = false
    @visited = nil
  end

  def audit(counts)
    answer = classify
    counts[answer.first] += 1
    exact = outputs.sort
    raise unless expansion == exact
    pooled = expansion(pool: true)
    visited = expansion(pool: :visited)
    raise unless (exact - visited).empty? && (visited - pooled).empty?
    counts[:visited_leak] += 1 if visited != exact
    counts[:different_domains] += 1 if @sources.values.uniq.size > 1
    counts[:restricted] += 1 if @sources.values.any? { _1 != DOMAIN }
    counts[:leak] += 1 if pooled != exact
    pooled_types = pooled.map { %w[true false].include?(_1) ? "bool" : _1 }.uniq
    if answer.first != :alternative && pooled_types.size > 1
      counts[:lost_singleton] += 1
      counts[[:lost, answer.first]] += 1
      counts[:visited_lost] += 1 if visited.map { %w[true false].include?(_1) ? "bool" : _1 }.uniq.size > 1
    end
    answer
  end

  def self.measure(source, totals)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    closed = scanner.build.close
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      next unless ResponseRoute.nodes(body).any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      totals.each do |mode, counts|
        model = new(body) do |node|
          if mode == :shapes && SHAPES.key?(node.type)
            next [SHAPES.fetch(node.type)]
          end
          next DOMAIN unless node.is_a?(Prism::CallNode) && !node.block &&
            !node.safe_navigation? && !node.attribute_write?
          dest = scanner.origin(node, key)
          next DOMAIN unless dest && dest.last != "initialize"
          label = closed[scanner.method_id(dest)]&.type
          next DOMAIN unless label
          label == "bool" ? %w[true false] : [label]
        end
        model.audit(counts)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  totals = { closed: Hash.new(0), shapes: Hash.new(0) }
  ARGV.each { |root| SourceDomains.measure(Input.read(root), totals) }
  p totals
end
