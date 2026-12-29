# frozen_string_literal: true

require_relative "origin_limits"
require_relative "receiver_limits"

module Chain
  class FixedBarriers
    def self.report(data,runs,projects)
      origins = OriginLimits.groups(data,projects)
      keys = nil
      PaidLimits.measure(data,nil) { |chosen| keys = chosen }
      p keys.map { |i,key|
        if data[i][3].include?(key)
          next [:review,:memo] unless key.start_with?("review:[")
          id,index,step = JSON.parse(key.delete_prefix("review:"))
          request = runs[i][5].fetch(id)[index]
          [:review, step.zero? ? ReceiverLimits.family(request.first) : :later]
        elsif data[i][2].include?(key)
          [:external,origins[i].fetch(key)]
        else
          [:slot,key[0]]
        end
      }.tally
      totals = Hash.new(0)
      data.each_with_index do |(graph,ids,extra,fees,missing,kinds),i|
        model = Minimum.new(graph)
        paid = keys.filter_map { |j,key| key if i == j }.to_set
        targets = (model.inputs.keys & (ids - missing)).to_set - paid
        both = extra | fees
        {none: [],reviews: fees, external: extra,both: both}.each do |kind,free|
          totals[kind] += (model.close(paid | free) & targets).size
        end
        open = targets - model.close(paid | both)
        totals[:still_open] += open.size
        (open & model.forced).each { |id| totals[[id[0],kinds[id]]] += 1 }
        totals[:downstream_or_cycle] += (open - model.forced).size
      end
      p totals
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::FixedBarriers.report(data,runs,pairs.map(&:last))
end
