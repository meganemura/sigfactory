# frozen_string_literal: true

require_relative "unit_ceiling"

module Chain
  class OwnerWaivers
    def self.bound(widths,groups)
      costs = UnitCeiling.costs(groups)
      free = 3934 - widths.sum - groups.values.sum
      scenarios = (0..389).map do |units|
        remaining = 389-units
        needed = 3541-free-widths.max(units).sum
        next if needed >= costs.size
        affordable = (costs.bsearch_index { |c| c > remaining } || costs.size)-1
        [[needed-affordable,0].max,[costs[[needed,0].max]-remaining,0].max]
      end.compact
      [scenarios.map(&:first).min,scenarios.map(&:last).min]
    end

    def self.report(data)
      PaidLimits.measure(data,nil) do |keys|
        [:remaining,:all].each do |mode|
          widths = []
          groups = Hash.new(0)
          data.each_with_index do |(g,ids,extra,fees,missing,_),i|
            paid = keys.filter_map { |j,key| key if i == j }.to_set
            model = Minimum.new(g)
            targets = ids.grep_v(/^m:.*#initialize$/).to_set
            stops = (targets - missing) & model.forced
            stops -= model.close(paid | extra | fees) if mode == :remaining
            widths.concat(stops.map { |id| UnitCeiling.unit(id,:owner,nil,nil) }.tally.values)
            (targets - stops).each do |id|
              checks = g.rows.fetch(id,[]).filter_map { |e| [i,e.source] if fees.include?(e.source) }.to_set
              groups[checks] += 1 unless checks.empty?
            end
          end
          p mode: mode, stops: widths.sum, units: widths.size, reviews: groups.values.sum,
            free_review: UnitCeiling.curve(widths,[0],3934-widths.sum,4), minimum: bound(widths,groups)
        end
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::OwnerWaivers.report(data)
end
