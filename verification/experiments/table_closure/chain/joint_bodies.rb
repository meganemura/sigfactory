# frozen_string_literal: true

require_relative "send_reviews"
require_relative "expression_flow"

module Chain
  class JointBodies < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      start = graph.rows.fetch(target,[]).size
      result = super
      @body_contexts ||= {}.compare_by_identity
      graph.rows.fetch(target,[]).drop(start).each do |e|
        @body_contexts[e] ||= [key,expr] if e.stop
      end
      result
    end

    def body_context(edge)
      key,expr = @body_contexts&.fetch(edge,nil)
      nodes = defs.fetch(key,[])
      return unless nodes.one? && expr && nodes.first.body
      key if ResponseRoute.nodes(nodes.first.body).any? { |n| n.equal?(expr) }
    end

    def body_overlap(edges)
      keys = edges.map { |e| body_context(e) }
      return :unknown if keys.include?(nil)
      return :same if keys.uniq.one?
      by_kind = edges.zip(keys).group_by { |e,_| ResidualBoundaries.family(e.stop) }
      common = by_kind.values.map { |rows| rows.map(&:last).to_set }.reduce(:&)
      common.empty? ? :separate : :partial
    end

    def self.report(pairs,projects)
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      reasons = Hash.new(0)
      FamilyCombinations.report(data,projects) do |i,id,sets,paid|
        next unless sets == [%i[send local]]
        graph = data[i].first
        edges = SendReviews.walk(graph,id,paid).flat_map { |key| graph.rows.fetch(key) }.select(&:stop)
        raise unless edges.map { |e| ResidualBoundaries.family(e.stop) }.uniq.sort == %i[local send]
        status = scans[i].body_overlap(edges)
        groups[status] << [i,id]
        reasons[[status,edges.map(&:stop).uniq.sort]] += 1
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p reasons
    end
  end
end
