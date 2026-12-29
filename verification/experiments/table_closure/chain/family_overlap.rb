# frozen_string_literal: true

require_relative "send_reviews"

module Chain
  class FamilyOverlap
    def self.inputs(row,id,paid)
      graph,_,extra,fees = row
      inputs = Set.new
      SendReviews.walk(graph,id,paid).each do |key|
        if fees.include?(key)
          inputs << [:reviews,key]
        elsif extra.include?(key)
          inputs << [:contracts,key]
        else
          graph.rows.fetch(key).each_with_index do |edge,j|
            inputs << [ResidualBoundaries.family(edge.stop),key,j] if edge.stop
          end
        end
      end
      inputs
    end

    def self.report(data,projects)
      chosen = nil
      base,following, = PaidLimits.measure(data,nil) { |keys| chosen = keys }
      needs = {}
      kinds = {}
      uses = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        paid = chosen.filter_map { |app,key| key if app == i }.to_set
        FamilyCombinations.minimal(row,paid).each do |id,sets|
          target = [i,id]
          keys = inputs(row,id,paid)
          raise "family mismatch" unless sets.one? && sets.first.to_set == keys.map(&:first).to_set
          kinds[target] = sets.first
          needs[target] = keys.map { |k| [i,*k] }
          needs[target].each { |k| uses[k] << target }
        end
      end
      yield needs,uses,base.size + following.size,chosen if block_given?
      masks = CohortCurve.masks(needs.keys.to_set,projects)
      cross = uses.select { |_,ids| ids.map { |id| kinds[id] }.uniq.size > 1 }
      cross.group_by { |k,_| k[1] }.each do |kind,rows|
        p [kind,rows.size,CohortCurve.counts(rows.map(&:last).reduce(:|),masks)]
      end
      p [uses.size,uses.values.map(&:size).max,cross.size,CohortCurve.counts(cross.values.reduce(Set.new,:|),masks)]
      needs.group_by do |id,keys|
        [kinds[id].size > 1, keys.any? { |k| uses[k].one? },keys.any? { |k| cross.key?(k) }]
      end.each { |k,rows| p [k,CohortCurve.counts(rows.map(&:first).to_set,masks)] }
    end
  end
end
