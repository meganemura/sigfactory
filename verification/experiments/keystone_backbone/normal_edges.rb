# frozen_string_literal: true

require_relative "site_ranking"

class NormalEdges < SiteRanking
  class Trace < FieldOrigins::Substituted
    def roots = @roots ||= Hash.new { |h, k| h[k] = [] }

    def edge(target, kind, key, expr, requires = [])
      start = graph.rows.fetch(target, []).size
      children = []
      (@stack ||= []) << children
      super.tap do
        @stack.pop
        leaves = graph.rows.fetch(target).drop(start)
        tree = [expr, children, leaves]
        (@stack.last || roots[target]) << tree
      end
    end
  end

  def initialize(source)
    super
    trace = Trace.new.initialize_mode(%i[branch short_circuit receiver])
    trace.scan(Prism.parse(source).value)
    raise unless trace.build.rows == @rows
    @trees = trace.roots
    @copies = trace.graph.rows
    @full = @base | self.class.core.keys | %i[other1 other2]
  end

  def evaluate(tree, domains, modes, seen)
    node, children, leaves = tree
    if children.empty?
      raise unless leaves.one?
      if node.is_a?(Prism::CallNode) && %i[raise fail].include?(node.name) &&
         (!node.receiver || node.receiver.slice == "::Kernel") && !node.safe_navigation?
        seen << :exit
        return [] if modes.include?(:exit)
      end
      return domains.fetch(leaves.first)
    end
    values = children.map { |child| evaluate(child, domains, modes, seen) }
    if node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)
      seen << :short
      if modes.include?(:short)
        raise unless values.size == 2
        right, kept = values.first.partition { |v| %w[nil false].include?(v) == node.is_a?(Prism::OrNode) }
        return right.empty? ? kept : kept | values.last
      end
    end
    values.reduce(:|)
  end

  def audit(c)
    f = models(:none, wide: true)
    @ids.each do |id|
      c[[:f, f[id].size == 1 ? 1 : 2]] += 1
      trees = @trees.fetch(id, [])
      edges = @copies.fetch(id, [])
      traced = trees.flat_map(&:last).map(&:object_id).to_set
      trees = trees + edges.reject { |e| traced.include?(e.object_id) }.map { |e| [nil, [], [e]] }
      domains = [{}, f].map do |table|
        map = {}.compare_by_identity
        edges.zip(@rows.fetch(id, [])).each do |copy, original|
          raise unless copy == original
          map[copy] = edge_domain(original, table, :ordinary) || @full
        end
        map
      end
      seen = Set.new
      original = trees.map { |tree| evaluate(tree, domains.last, [], seen) }.reduce(:|) || @full
      raise unless (f[id] - original).empty?
      [[:short], [:exit], [:short, :exit]].each do |modes|
        name = modes.one? ? modes.first : :both
        domains.each_with_index do |map, i|
          union = trees.map { |tree| evaluate(tree, map, modes, seen) }.reduce(:|) || @full
          result = i.zero? ? (seen.intersect?(modes.to_set) ? union : @full) : f[id] & union
          c[[name, i, [result.size, 2].min]] += 1
          next unless i == 1 && f[id].size > 1
          c[[name, :gain]] += 1 if result.one?
          c[[:label, result.first]] += 1 if name == :exit && result.one?
          c[[name, :narrow]] += 1 if result.size < f[id].size
        end
      end
      seen.each { |k| c[[k, :open]] += 1 } if f[id].size > 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| NormalEdges.new(Input.read(root)).audit(counts) }
  p counts
end
