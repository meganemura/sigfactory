# frozen_string_literal: true

require_relative "outcome_checks"

module Chain
  class IndividualProofs
    def self.grants(data)
      data.map do |g,ids,_,_,missing,_|
        targets = ids.grep_v(/^m:.*#initialize$/) - missing
        (targets - Minimum.new(g).close([]).to_a).to_h { |id| [id,:reviewable] }
      end
    end

    def self.trials(data)
      original = PaidLimits.measure(data,nil)
      upper = original.take(2).sum(&:size) + data.sum { _1[1].grep_v(/^m:.*#initialize$/).size } / 10
      trial = OutcomeChecks.gate(data,grants(data),[:reviewable])
      outcome = PaidLimits.measure(trial,nil)
      raise "Exceeded substitution bound" if outcome.take(2).sum(&:size) > upper
      p upper: upper
      { original: original, individual: outcome }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::PaidLimits.report(data, Chain::IndividualProofs.trials(data), pairs.map(&:last))
end
