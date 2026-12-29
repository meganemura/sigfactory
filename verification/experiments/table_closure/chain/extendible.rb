# frozen_string_literal: true

require_relative "protected_hull"

module Chain
  class Extendible < ProtectedHull
    # Only a directly chosen target can lose credit. Once the target
    # choices are fixed, adding every non-target is always optimal.
    def completions
      keys = components.flat_map(&:first).to_set
      outside = keys - ways.keys
      candidates = keys - outside
      best = score(ways, outside)
      return [outside] if best == ways.size
      plans = candidates.filter_map do |key|
        inputs = outside | [key]
        inputs if score(ways, inputs) == ways.size - 1
      end
      plans << outside if best == ways.size - 1
      raise "More than one missing target" if plans.empty?
      plans
    end

    def report(shared)
      plans = completions
      limit = population / 10
      goal = (population * 2).ceildiv(5)
      protected = protected_targets
      raise "Protected target permitted" unless plans.all? { |s| s.disjoint?(protected) }
      curves = plans.map do |plan|
        check(plan, ways.size - 1)
        solver = Residual.new(ProofReuse.restrict(ways, plan))
        states = solver.ranges
        [limit, states.index { _1.gain >= goal }, states.index(states.last)].each do |k|
          state = states.fetch(k)
          inputs = solver.selected(state)
          raise "Not extendible" unless inputs.size <= k && inputs.subset?(plan)
          check(inputs, state.gain)
        end
        states.map(&:gain)
      end
      allowed = components.flat_map(&:first).to_set - protected
      restricted = Residual.new(ProofReuse.restrict(ways, allowed)).ranges.map(&:gain)
      optimum = Residual.new(ways).ranges.map(&:gain)
      exact = optimum.each_index.map { |k| curves.map { |v| v[k] || v.last }.max }
      gap = exact.each_index.map { |k| (restricted[k] || restricted.last) - exact[k] }
      raise "Invalid bound" if gap.min.negative?
      differences = optimum.zip(exact).map { |a,b| a-b }
      p shared: shared, plans: plans.size, targets: ways.size, maximum: exact.last,
        budget: exact[limit], threshold: exact.index { _1 >= goal }, saturation: exact.index(exact.last),
        protection_gap: gap.max, first_conflict: differences.index(&:positive?),
        worst: differences.max, first_worst: differences.index(differences.max)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::Extendible.new(runs, shared).report(shared) }
end
