# frozen_string_literal: true

require_relative "site_ranking"

class BranchRanking < SiteRanking
  def selected?(kind, id, edges)
    return edges.one? && selected?(:shared, id, edges) if kind == :shared_copy
    return super unless kind == :shared
    edges.any? { |e| !e.message && @shared.include?(e.source) }
  end

  def audit(c)
    users = Hash.new { |h, k| h[k] = Set.new }
    @rows.each do |id, edges|
      edges.each { |e| users[e.source] << id if e.source && !e.message }
    end
    @shared = users.select { |_, ids| ids.size >= 2 }.keys.to_set
    f = models(:none, wide: true)
    only = models(:shared, wide: true, forward: false)
    both = models(:shared, wide: true)
    copies = models(:shared_copy, wide: true)
    tests = Hash.new { |h, k| h[k] = Set.new }
    @scan.defs.each do |key, bodies|
      next unless bodies.one?
      id = @scan.method_id(key)
      next unless f.fetch(id, []).size > 1
      nodes = ResponseRoute.nodes(bodies.first)
      branches = nodes.select { |n| n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode) }
      branches.each do |branch|
        ResponseRoute.nodes(branch.predicate).grep(Prism::CallNode).each do |call|
          case call.name
          when :instance_of? then tests[:exact] << id
          when :is_a?, :kind_of? then tests[:subclass] << id
          when :nil? then tests[:nil] << id
          end
        end
      end
      edges = @rows.fetch(id)
      next if branches.empty? || edges.size < 2
      c[:branch] += 1
      singles = edges.filter_map do |edge|
        values = edge_domain(edge, f, :ordinary)
        values.first if values&.one?
      end.uniq
      next if singles.empty?
      c[:prunable] += 1
      c[:nil_only] += 1 if singles == ["nil"]
      c[:choice] += 1 if singles.size > 1
      c[:tail] += 1 if bodies.first.body.is_a?(Prism::StatementsNode) &&
                       branches.include?(bodies.first.body.body.last)
    end
    tests.each { |kind, ids| c[kind] += ids.size }
    @ids.each do |id|
      [f, only, both].each_with_index { |t, i| c[[i, [2, t.fetch(id).size].min]] += 1 }
      c[:copy_gain] += 1 if copies[id].one? && f[id].size > 1
      next unless both[id].one? && f[id].size > 1
      c[:shared_extra] += 1
      c[:joint] += 1 unless only[id].one?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| BranchRanking.new(Input.read(root)).audit(counts) }
  p counts
end
