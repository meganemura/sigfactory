# frozen_string_literal: true

require_relative "family_overlap"

module Chain
  module InputFanout
    # Charge each edge or token once across all targets depending on it.
    def self.audit(needs,uses,required)
      raise ArgumentError unless required.between?(0,needs.size)
      solo = Hash.new(0)
      groups = Hash.new { |h,k| h[k] = Set.new }
      weights = needs.map do |target,inputs|
        raise "invalid inputs" if inputs.empty? || inputs.uniq != inputs
        if inputs.one?
          solo[inputs.first] += 1
          groups[:single] << target
          groups[[:single,inputs.first[1]]] << target
        else
          groups[:joint] << target
          groups[[:joint,inputs.size.clamp(2,4)]] << target
        end
        inputs.sum { |key| Rational(1,uses.fetch(key).size) }
      end
      raise "weight mismatch" unless weights.sum == uses.size
      joint_only = uses.keys.reject { |key| solo.key?(key) }.to_set
      needs.each do |target,inputs|
        next if inputs.one?
        n = inputs.count { |key| joint_only.include?(key) }
        groups[n.zero? ? :solo_pool : n == inputs.size ? :joint_pool : :mixed_pool] << target
      end
      [groups,solo.values.tally,weights.sort.take(required).sum.ceil]
    end

    def self.report(data,projects)
      FamilyOverlap.report(data,projects) do |needs,uses,score,_|
        groups,histogram,floor = audit(needs,uses,3541-score)
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
        p solo: histogram, joint_only: uses.size-histogram.values.sum, minimum_inputs_bound: floor
      end
    end
  end
end
