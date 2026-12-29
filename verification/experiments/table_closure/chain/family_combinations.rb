# frozen_string_literal: true

require_relative "family_reach"

module Chain
  class FamilyCombinations < FamilyReach
    def self.minimal(row,paid)
      ways = Hash.new { |h,k| h[k] = [] }
      (0..FAMILIES.size).each do |n|
        FAMILIES.combination(n) do |allowed|
          reached, = reach(row,paid,allowed)
          reached.each do |id|
            next if ways[id].any? { |prior| (prior - allowed).empty? }
            ways[id] << allowed
          end
        end
      end
      ways.reject { |_,sets| sets.first.empty? }
    end

    def self.report(data,projects)
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        paid = chosen.filter_map { |j,id| id if i == j }.to_set
        minimal(row,paid).each do |id,sets|
          next if sets.first.size < 2
          groups[sets] << [i,id]
          yield i,id,sets,paid if block_given?
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.sort_by { |_,v| -v.size }.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      groups.group_by { |k,_| k.first.size }.each do |n,rows|
        p [n,CohortCurve.counts(rows.map(&:last).reduce(:|),masks)]
      end
      p [:alternatives,groups.sum { |k,v| k.one? ? 0 : v.size }]
    end
  end
end
