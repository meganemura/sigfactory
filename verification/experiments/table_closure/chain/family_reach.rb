# frozen_string_literal: true

require_relative "residual_boundaries"

module Chain
  class FamilyReach
    FAMILIES = %i[entry send local other reviews contracts].freeze

    def self.reach(row,paid,allowed)
      graph,ids,extra,fees,missing = row
      targets = ids.grep_v(/^m:.*#initialize$/).to_set - missing
      copy = Graph.new
      direct = Set.new
      graph.rows.each do |id,edges|
        copy.rows[id] = edges.map do |edge|
          next edge unless edge.stop && targets.include?(id) && allowed.include?(ResidualBoundaries.family(edge.stop))
          direct << id
          edge.with(stop: nil,literal: :optimistic)
        end
      end
      seeds = paid.dup
      seeds.merge(fees) if allowed.include?(:reviews)
      seeds.merge(extra) if allowed.include?(:contracts)
      [Minimum.new(copy).close(seeds) & targets,direct]
    end

    def self.report(data,projects)
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        paid = chosen.filter_map { |j,id| id if i == j }.to_set
        known, = reach(row,paid,[])
        all, = reach(row,paid,FAMILIES)
        singles = Set.new
        record = ->(key,set) { set.each { |id| groups[key] << [i,id] } }
        (FAMILIES.map { [_1] } + [FAMILIES.take(4),FAMILIES]).each do |allowed|
          reached,direct = reach(row,paid,allowed)
          gain = reached - known
          record.call([allowed,:direct],gain & direct)
          record.call([allowed,:following],gain - direct)
          next unless allowed.one?
          singles.merge(gain)
          without, = reach(row,paid,FAMILIES - allowed)
          record.call([allowed,:necessary],all - without)
        end
        record.call(:joint_only,all - known - singles)
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
