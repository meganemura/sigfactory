# frozen_string_literal: true

require_relative "unit_ceiling"

module Chain
  class OverlapFloor
    def self.minimum(widths,needed)
      sum = 0
      return 0 if needed <= 0
      widths.sort.reverse.each_with_index do |width,i|
        sum += width
        return i+1 if sum >= needed
      end
      Float::INFINITY
    end

    def self.report(data)
      all = Hash.new(0)
      solo = Hash.new(0)
      groups = Hash.new(0)
      data.each_with_index do |(g,ids,_,fees,missing,_),i|
        stops = Minimum.new(g).forced - missing
        ids.grep_v(/^m:.*#initialize$/).each do |id|
          checks = g.rows.fetch(id,[]).filter_map { |e| [i,e.source] if fees.include?(e.source) }.to_set
          groups[checks] += 1 unless checks.empty?
          next unless stops.include?(id)
          owner = [i,UnitCeiling.unit(id,:owner,nil,nil)]
          all[owner] += 1
          solo[owner] += 1 if checks.empty?
        end
      end
      costs = UnitCeiling.costs(groups)
      reviewed = groups.values.sum
      p stops: all.values.sum, only_stop: solo.values.sum, reviewed: reviewed
      floor = minimum(all.values,all.values.sum-393)
      bounds = (0..393).filter_map do |omitted|
        units = [floor,minimum(solo.values,solo.values.sum-omitted)].max
        need = reviewed-393+omitted
        next if units > 389
        left = 389-units
        paid = (costs.bsearch_index { |n| n > left } || costs.size)-1
        [need-paid,costs.fetch(need)-left]
      end
      p targets: bounds.map(&:first).min, checks: bounds.map(&:last).min
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::OverlapFloor.report(data)
end
