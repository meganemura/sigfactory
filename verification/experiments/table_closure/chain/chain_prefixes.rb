# frozen_string_literal: true

require_relative "paired_evidence"

module Chain
  module ChainPrefixes
    def self.prefix(fee,demands)
      id,index,step = JSON.parse(fee.delete_prefix("review:"))
      request = demands.fetch(id).fetch(index)
      [request.first,request.last.take(step+1)]
    end

    def self.report(data,runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      targets = []
      visit = lambda do |i,origins,kind|
        next unless kind == :chain
        keys = (origins.map(&:first).to_set & data[i][3]).map do |fee|
          key = [i,*prefix(fee,runs[i][5])]
          groups[key] << fee
          key
        end
        targets << keys
      end
      PairedEvidence.report(data,runs,visit: visit)
      repeated = groups.select { |_,fees| fees.size > 1 }
      p targets: targets.size, reviews: groups.values.sum(&:size), widths: groups.values.map(&:size).tally,
        any: targets.count { |keys| keys.any? { |key| repeated.key?(key) } },
        all: targets.count { |keys| keys.all? { |key| repeated.key?(key) } },
        depths: groups.keys.group_by { |key| key.last.size }.transform_values { |keys| keys.sum { |key| groups[key].size - 1 } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ChainPrefixes.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs)
end
