# frozen_string_literal: true

require_relative "path_price"

module Chain
  class UnitComponents < Placement
    def split
      singles, other = components.partition { |keys, rows| keys.one? && rows.one? }
      keys = singles.map { |inputs, _| inputs.first }
      raise "Invalid unit" unless singles.all? { |inputs, rows| score(rows, inputs.to_set) == 1 }
      [keys, other.map(&:last).reduce({}, :merge)]
    end

    def self.extrema(curve, units, k, width: 1)
      values = (0..[(units + width - 1) / width, k].min).group_by { |j| [j * width, units].min + (curve[k - j] || curve.last).gain }
      best = values.keys.max
      [best, *values.fetch(best).minmax]
    end

    def report(runs)
      runs.each_with_index do |(_, _, graph, ids, extra, demands, missing), i|
        projected = InputCut.project(graph, ids + extra.to_a, Set.new, demands)
        add(i, projected, missing, ids, writers: false, literals: true, additional: extra)
      end
      keys, rest = split
      states = Residual.new(ways).ranges
      curve = Residual.new(rest).ranges
      budget = population / 10
      threshold = states.index { _1.gain * 5 >= population * 2 }
      p units: keys.map { |i, id| runs[i][4].include?(id) ? :external : id[0] }.tally,
        other_max: curve.last.gain, increments: states[budget..threshold].each_cons(2).map { |a,b| b.gain - a.gain }.tally
      # Optimistic partition into full bundles and at most one remainder.
      [1, 2, 3, 4, 5, 6, keys.size].uniq.each do |width|
        best, low, high = UnitComponents.extrema(curve, keys.size, budget, width: width)
        p width: width, best: best, chosen_groups: [low, high]
      end
      external = keys.count { |i, id| runs[i][4].include?(id) }
      if external.positive?
        # One group for every external unit together, or skip it altogether.
        left = keys.size - external
        skip = UnitComponents.extrema(curve, left, budget).first
        take = external + UnitComponents.extrema(curve, left, budget - 1).first
        p external_bundle: [skip, take].max
      end
      states.each_with_index do |state, k|
        gain, low, high = UnitComponents.extrema(curve, keys.size, k)
        raise "Split mismatch" unless gain == state.gain
        p k: k, gain: gain, units: [low, high] if [budget, threshold].include?(k)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::UnitComponents.new.report(ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) })
end
