# frozen_string_literal: true

require_relative "evidence_floor"

module Chain
  class BatchFloor
    # Erase ordinary slot dependencies. A new check can discharge
    # direct obligations for at most width targets. Existing checks
    # keep their own buckets. Never count one decision in both lists.
    def self.bound(total,free,sizes,budget,width)
      choices = sizes.sort.reverse.take_while { _1 > width }.take(budget)
      [total,free + choices.sum + (budget-choices.size)*width].min
    end

    def self.report(data)
      cells,sizes = EvidenceFloor.counts(data)
      total = cells.values.sum
      free = cells.fetch([false,false,false])
      budget = total / 10
      (1..8).each do |width|
        maximum = bound(total,free,sizes,budget,width)
        p width: width, maximum: maximum, gap: [total-budget-maximum,0].max
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  Chain::BatchFloor.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
