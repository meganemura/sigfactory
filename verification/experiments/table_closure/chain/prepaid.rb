# frozen_string_literal: true

require_relative "receiver_roots"

module Chain
  class Prepaid
    attr_reader :runs, :frontier, :contracts, :baseline_paths

    def initialize(runs)
      @runs = runs
      @frontier = ReceiverCeiling.frontier(runs)
      @contracts = runs.each_with_index.flat_map { |run, i| run[3].map { [i, _1] } }.to_set
      @baseline_paths = frontier.ways.transform_values { |paths| paths.select { _1.subset?(contracts) } }
                                .reject { |_, paths| paths.empty? }
    end

    def project(paid)
      raise "Unknown contract" unless paid.subset?(contracts)
      moved = Set.new
      paths = {}
      frontier.ways.each do |id, options|
        residual = Supports.minimal(options.map { _1 - paid })
        if residual.any?(&:empty?)
          moved << id
        else
          paths[id] = residual
        end
      end
      [moved, paths]
    end

    def covered(choices)
      runs.each_with_index.flat_map do |(graph, missing, ids, _, demands), i|
        seeds = choices.filter_map { |app, id| id if i == app }
        known = ReceiverCeiling.close(graph, demands, seeds)
        (ids.grep_v(/^m:.*#initialize$/) - missing - seeds).filter_map { |id| [i, id] if known.include?(id) }
      end.to_set
    end

    def measure(paid, budget)
      moved, paths = project(paid)
      before = covered(Set.new)
      base = covered(paid)
      raise "Baseline mismatch" unless before.size == frontier.baseline && base == before | moved
      solver = ReceiverCeiling.new(paths)
      states = paths.empty? ? [ReceiverCeiling::Witness.new(0, 0)] : solver.ranges
      state = states[budget] || states.last
      selected = solver.selected(state)
      raise "Budget mismatch" unless selected.size <= budget && selected.disjoint?(paid)
      actual = covered(paid | selected) - base
      expected = paths.filter_map { |id, ways| id if !selected.include?(id) && ways.any? { _1.subset?(selected) } }
      raise "Replay mismatch" unless actual == expected.to_set && actual.size == state.gain
      outside = (selected & contracts).size
      { prepaid: paid.size, base: base.size, moved: moved.size, followers: actual.size,
        covered: base.size + actual.size, external: outside, slots: selected.size - outside,
        saturation: states.index(states.last), maximum: states.last.gain }
    end

    def minimum_prepayment(budget)
      optimizer = ReceiverCeiling.new(frontier.ways)
      curve = optimizer.ranges
      least = [curve.index(curve.last) - budget, 0].max
      full = optimizer.selected(curve.last)
      inputs = (full & contracts).to_a
      raise "Insufficient external choices in witness" if inputs.size < least
      paid = inputs.take(least).to_set
      result = measure(paid, budget)
      raise "Missed maximum" unless result[:covered] == frontier.baseline + curve.last.gain
      [least, result]
    end

    def report
      plans = ReceiverCeiling.new(baseline_paths)
      curve = plans.ranges
      p available: contracts.size, population: frontier.population
      [0, 10, 42, 100, curve.index(curve.last)].uniq.each do |k|
        next unless curve[k]
        p measure(plans.selected(curve[k]), frontier.population / 10)
      end
      p measure(contracts, frontier.population / 10)
      p minimum: minimum_prepayment(frontier.population / 10)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ReceiverRoots.extract(*_1) }
  Chain::Prepaid.new(runs).report
end
