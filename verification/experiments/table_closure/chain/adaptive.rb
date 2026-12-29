# frozen_string_literal: true

require_relative "paid_curve"

module Chain
  class Adaptive < PaidCurve
    # Consider one remaining proof at a time. Already reached targets
    # stay in the score because selecting them forfeits their credit.
    def proposal(keys, rows, chosen, mode)
      return super if mode == 1
      pending = {}
      reached = Set.new
      rows.each do |id, paths|
        next if chosen.include?(id)
        if paths.any? { _1.subset?(chosen) }
          reached << id
        else
          pending[id] = Supports.minimal(paths.map { _1 - chosen })
        end
      end
      batches = pending.values.flatten.uniq
      batches.select! { _1.size <= mode } if mode.is_a?(Integer)
      candidates = batches.filter_map do |batch|
        gain = score(pending, batch) - (batch & reached).size
        next unless gain.positive?
        [Rational(gain, batch.size), batch.to_a.sort]
      end
      candidates.max_by { |density, batch| [density, -batch.size] }
    end

    def compare_orders(shared)
      exact = Residual.new(ways).ranges.map(&:gain)
      goal = (2 * population).ceildiv(5)
      limit = population / 10
      p shared: shared, optimal: exact[limit], threshold: exact.index { _1 >= goal }
      [1, 2, 3, :full].each do |mode|
        sequence = order(mode)
        selected = Set.new
        gains = [0] + sequence.map { |key| score(ways, selected.add(key)) }
        raise "Duplicate" unless selected.size == sequence.size
        gaps = (0...[exact.size, gains.size].max).map do |k|
          (exact[k] || exact.last) - (gains[k] || gains.last)
        end
        raise "Exceeded optimum" if gaps.min.negative?
        cross = gains.index { _1 >= goal }
        [limit, cross, sequence.size, gaps.index(gaps.max)].compact.uniq.each do |k|
          check(sequence.take(k).to_set, gains[k] || gains.last)
        end
        p mode: mode, at_budget: gains[limit] || gains.last, threshold: cross,
          final: gains.last, cost: sequence.size, worst: gaps.max, at: gaps.index(gaps.max),
          through_budget: gaps.take(limit + 1).max, drops: gains.each_cons(2).count { |a,b| a > b }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::Adaptive.new(runs, shared).compare_orders(shared) }
end
