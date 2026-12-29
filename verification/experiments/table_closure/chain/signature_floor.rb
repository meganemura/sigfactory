# frozen_string_literal: true

require_relative "evidence_floor"

module Chain
  class SignatureFloor
    def self.method_key(id)
      return id if id.start_with?("m:")
      return unless id.start_with?("p:")
      method = id.delete_prefix("p:").split("(",2).first
      "m:" + method.sub("#self.",".")
    end

    def self.report(data)
      cells,sizes = EvidenceFloor.counts(data)
      total = cells.values.sum
      free = cells.fetch([false,false,false])
      groups = data.flat_map do |g,ids,extra,fees,missing,_|
        ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
          next unless missing.include?(id) || g.rows.fetch(id).any? { |e| e.stop || fees.include?(e.source) || extra.include?(e.source) }
          method_key(id)
        end.tally.values
      end
      budget = total/10
      ceiling = [total,free + (sizes+groups).sort.reverse.take(budget).sum].min
      p groups: groups.size, widths: groups.tally, ceiling: ceiling, deficit: [total-budget-ceiling,0].max
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  Chain::SignatureFloor.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
