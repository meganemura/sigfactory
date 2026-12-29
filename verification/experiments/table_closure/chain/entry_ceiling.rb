# frozen_string_literal: true

require_relative "entry_candidates"

module Chain
  class EntryCeiling
    def self.relax(graph,keys)
      copy = Graph.new
      graph.rows.each do |id,edges|
        copy.rows[id] = edges.map do |edge|
          next edge unless keys.include?(id) && ResidualBoundaries.family(edge.stop) == :entry
          edge.with(stop: nil,literal: :optimistic)
        end
      end
      Minimum.new(copy)
    end

    def self.report(data,projects,roots)
      rows = Hash.new { |h,i| h[i] = {} }
      EntryCandidates.report(data,projects,roots) do |i,id,keys,_,status|
        rows[i][id] = keys if %i[only_literal single multiple].include?(status)
      end
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |(graph,ids,extra,fees,missing),i|
        paid = chosen.filter_map { |j,id| id if i == j }.to_set
        targets = rows[i].keys.to_set
        keys = rows[i].values.flatten.to_set
        model = relax(graph,keys)
        original = Minimum.new(graph).close(paid)
        gain = (model.close(paid) - original) & (ids.to_set - missing)
        reviews = model.close(paid | fees)
        contracts = model.close(paid | fees | extra)
        { roots: keys, direct: gain & keys, downstream: gain - keys,
          reached: targets & gain, outside: gain - targets,
          reviews: (targets - gain) & reviews, contracts: (targets - reviews) & contracts,
          blocked: targets - contracts }.each do |kind,set|
          set.each { |id| groups[kind] << [i,id] }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
