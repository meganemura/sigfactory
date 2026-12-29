# frozen_string_literal: true

require_relative "contract_limits"

module Chain
  class ConstructorBudget
    def self.relax(graph)
      copy = Graph.new
      graph.rows.each do |id,edges|
        copy.rows[id] = edges.map do |edge|
          edge.stop == :external_constructor ? edge.with(stop: nil,literal: :optimistic) : edge
        end
      end
      copy
    end

    def self.report(data,runs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      data.each_with_index do |(graph,ids,_,fees,missing),i|
        paid = chosen.filter_map { |j,id| id if i == j }.to_set
        targets = ids.grep_v(/^m:.*#initialize$/).to_set
        add = ->(kind,set) { set.each { |id| groups[kind] << [i,id] } }
        add.call(:population,targets)
        direct = Set.new
        runs[i][5].each do |id,calls|
          calls.each_with_index do |request,j|
            keys = PathPrice.keys(id,j,request,false)
            request.last.each_with_index { |name,k| direct << keys[k] if name.to_s == "new" }
          end
        end
        raise unless direct.subset?(fees)
        p [fees.size,direct.size,(direct & paid).size]
        targets -= missing
        model = Minimum.new(graph)
        revised = Minimum.new(relax(graph))
        known = model.close(paid)
        add.call(:ordinary, targets.select { |id| graph.rows.fetch(id,[]).any? { _1.requires.include?(:ordinary_new) } })
        add.call(:external, targets & (graph.rows.select { |_,edges| edges.any? { _1.stop == :external_constructor } }.keys.to_set))
        add.call(:review_only, targets & (model.close(paid | direct) - known))
        add.call(:external_only, targets & (revised.close(paid) - known))
        add.call(:both, targets & (revised.close(paid | direct) - known))
        add.call(:newly_unforced, targets & (model.forced - revised.forced))
      end
      masks = CohortCurve.masks(groups[:population],projects)
      groups.each { |kind,set| p [kind,CohortCurve.counts(set,masks)] }
    end
  end
end
