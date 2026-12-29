# frozen_string_literal: true

require_relative "direct_tie"
require_relative "proof_reuse"

module Chain
  class PrefixCore < Residual
    Core = Data.define(:gain, :bits, :possible) do
      def combine(other) = Core.new(gain + other.gain, bits | other.bits, possible | other.possible)

      def tie(other)
        return gain > other.gain ? self : other unless gain == other.gain
        Core.new(gain, bits & other.bits, possible | other.possible)
      end
    end

    def leaf(primary, secondary, selected)
      state = super
      Core.new(state.gain, state.bits, state.bits)
    end

    def self.report(runs, shared)
      f = Continuation.new(runs, shared)
      budget = f.population / 10
      goal = (2 * f.population).ceildiv(5)
      solver = new(f.ways)
      states = solver.ranges
      raise "Budget slack" unless states[budget].gain > states[budget-1].gain
      state = states.fetch(budget)
      core = solver.selected(state)
      possible = solver.selected(Witness.new(state.gain, state.possible))
      rest, constant = Continuation.attach(Continuation.residual(f.ways, core))
      suffix = ContinuationSolver.new(rest)
      curve = suffix.ranges
      k = curve.index { _1.gain + constant >= goal }
      plan = core | suffix.selected(curve[k])
      f.check(plan, curve[k].gain + constant)
      restricted = Residual.new(ProofReuse.restrict(f.ways, plan))
      first = restricted.ranges.fetch(budget)
      prefix = restricted.selected(first)
      raise "Outside plan" unless prefix.subset?(plan) && plan.size == core.size + k
      raise "Bound not attained" unless first.gain == state.gain && prefix.size == budget
      raise "Bad core" unless core.subset?(prefix) && prefix.subset?(possible)
      f.check(core, f.score(f.ways, core))
      f.check(prefix, first.gain)
      p within: first.gain, optimum: state.gain
      p shared: shared, mandatory: core.size, kinds: core.map { f.kind(_1) }.tally,
        direct: (core & f.ways.keys).size, possible: possible.size,
        core_gain: f.score(f.ways, core), lower: core.size + k, overlap: (plan & possible).size
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::PrefixCore.report(runs, shared) }
end
