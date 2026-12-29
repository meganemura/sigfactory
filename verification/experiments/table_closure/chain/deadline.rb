# frozen_string_literal: true

require_relative "prefix_core"

module Chain
  class Deadline < Continuation
    def bound(allowed)
      solver = Residual.new(ProofReuse.restrict(ways, allowed))
      states = solver.ranges
      [states.map(&:gain), solver.selected(states.fetch(population / 10))]
    end

    def report(shared)
      goal = (population * 2).ceildiv(5)
      budget = population / 10
      ties = PrefixCore.new(ways)
      states = ties.ranges
      deadline = states.index { _1.gain >= goal }
      final = states[deadline]
      raise "Overshoot" unless final.gain == goal
      core = ties.selected(final)
      union = ties.selected(final.with(bits: final.possible))
      ordinary = Residual.new(ways)
      plan = ordinary.selected(ordinary.ranges[deadline])
      raise "Invalid envelope" unless core.subset?(plan) && plan.subset?(union)
      check(plan, goal)
      common, prefix = bound(core)
      low, _ = bound(plan)
      high, _ = bound(union)
      raise "Invalid prefix" unless prefix.subset?(core) && prefix.size == budget
      raise "Open interval" unless common[budget] == high[budget]
      check(prefix, common[budget])
      gaps = (0..deadline).map { |k| (high[k] || high.last) - (low[k] || low.last) }
      raise "Not bounded" if gaps.min.negative?
      p shared: shared, deadline: deadline, mandatory: core.size, possible: union.size,
        early: [low[budget], high[budget]], unrestricted: states[budget].gain,
        common_through_budget: (0..budget).count { |k| common[k] == high[k] },
        open: gaps.count(&:positive?), widest: gaps.max
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::Deadline.new(runs, shared).report(shared) }
end
