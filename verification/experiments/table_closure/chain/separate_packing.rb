# frozen_string_literal: true

require_relative "bundle_width"

module Chain
  class SeparatePacking
    def self.cost(inputs, fixed, width, local:, &kind)
      counts = inputs.group_by { |key| [local && key.first, kind.call(key)] }
      counts.sum { |(_, type), group| type == fixed ? group.size : group.size.ceildiv(width) }
    end

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      budget = f.population / 10
      goal = (f.population * 2).ceildiv(5)
      %i[slot external].each do |kind|
        fixed = f.components.flat_map(&:first).select { f.kind(_1) == kind }.to_set
        width = shared ? 13 : 16
        lower = BundleWidth.new(f.ways, fixed, width - 1).ranges
        ceiling = (lower[budget * (width - 1)] || lower.last).gain
        raise "Width not certified" unless ceiling < goal
        solver = BundleWidth.new(f.ways, fixed, width)
        states = solver.ranges
        first = states.index { _1.gain >= goal }
        candidates = states.take(budget * width + 1).uniq.select { _1.gain >= goal }
        witnesses = candidates.map do |state|
          inputs = solver.selected(state)
          counts = f.check(inputs, state.gain)
          costs = [false, true].map { |local| cost(inputs, kind, width, local: local, &f.method(:kind)) }
          [state.gain, *costs, counts]
        end
        raise "No separate witness" unless witnesses.any? { |_, price,| price <= budget }
        p shared: shared, fixed: kind, width: width, narrower_upper: ceiling,
          decision_lower: first.ceildiv(width), witnesses: witnesses
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::SeparatePacking.report(runs, shared) }
end
