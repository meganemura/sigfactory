# frozen_string_literal: true

require_relative "hedging"

module Chain
  class CheckCost < Hedging
    # Keep the full-information comparator at the original budget.
    def charge(fee)
      raise ArgumentError unless fee.is_a?(Integer) && fee.between?(0, budget)
      copy = dup
      copy.instance_variable_set(:@budget, budget - fee)
      copy
    end

    def self.run(sweep)
      budget = sweep.anchor.size
      names = [:nominal, *sweep.scenarios] - [:dispatch]
      models = names.map { |name| sweep.frontier([name] - [:nominal]) }
      model = new(models, budget)
      weights = names.map { |n| %i[all_calls body_identity].include?(n) ? 1 : 0 }
      _, states = sweep.frontier([:dispatch]).optimal
      best = (states[budget] || states.last).last.gain
      (0..budget).each do |fee|
        missing = best - (states[budget - fee] || states.last).last.gain
        h = model.charge(fee)
        lower, losses, keys = h.oracle(weights)
        losses, keys = h.refine(losses, keys)
        raise "Budget exceeded" if keys.size > budget - fee
        yield fee, [lower, missing].max, [losses.max, missing].max, missing, keys.size
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  sweep = Chain::PremiseSweep.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) })
  Chain::CheckCost.run(sweep) { |*row| p row }
end
