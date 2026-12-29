# frozen_string_literal: true

require_relative "supports"

module Chain
  class Prefix < Frontier
    # A bundle spanning independent components cannot beat the best
    # component density, since its density is a weighted average.
    def proposal(keys, rows, chosen, width)
      before = score(rows, chosen)
      left = keys - chosen.to_a
      candidates = (1..[width, left.size].min).flat_map do |n|
        left.combination(n).filter_map do |batch|
          gain = score(rows, chosen | batch) - before
          [Rational(gain, n), batch] if gain.positive?
        end
      end
      candidates.max_by(&:first)
    end

    def order(width, first: nil)
      chosen = Set.new
      chosen << first if first
      blocks = components.map { |keys, rows| [keys, rows, proposal(keys, rows, chosen, width)] }
      loop do
        block = blocks.select(&:last).max_by { _1.last.first }
        break unless block
        keys, rows, (_, batch) = block
        until batch.empty?
          key = batch.max_by { score(rows, chosen | [_1]) }
          chosen << batch.delete(key)
        end
        block[2] = proposal(keys, rows, chosen, width)
      end
      chosen.to_a
    end

    def profile(exact, sequence)
      chosen = Set.new
      values = [0] + sequence.map { |key| score(ways, chosen.add(key)) }
      regret = (0..[exact.size, values.size].max - 1).map do |i|
        (exact[i] || exact.last) - (values[i] || values.last)
      end
      raise "Exceeded optimum" if regret.min.negative?
      { first: values.take(5), cost: chosen.size, final: values.last,
        worst: regret.max, misses: regret.count(&:positive?), last_miss: regret.rindex(&:positive?) }
    end

    # Lower bound for any irrevocable sequence, including one that waits.
    def lower_bound(exact)
      singles = []
      pairs = []
      components.each do |keys, rows|
        gains = keys.to_h { |x| [x, score(rows, Set[x])] }
        singles << gains.values.max
        keys.combination(2) do |x, y|
          pairs << [[gains[x], gains[y]].max, score(rows, Set[x, y])]
        end
      end
      pairs << [singles.max, singles.max(2).sum]
      pairs.map { |a, b| [exact[1] - a, exact[2] - b].max }.min
    end

    def compare
      exact, greedy, picks = curves
      one = order(1)
      raise "Different tie order" unless greedy == (0..one.size).map { score(ways, one.take(_1).to_set) }
      [1, 2, 3, components.map { _1.first.size }.max].uniq.to_h do |width|
        [width, profile(exact, order(width))]
      end.merge(lower: lower_bound(exact), locked: profile(exact, order(2, first: picks.fetch(1).first)))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::Supports.load(*_1) }
  [false, true].each do |literals|
    f = Chain::Prefix.new
    runs.each_with_index { |args, i| f.add(i, *args, writers: false, literals: literals) }
    p f.compare
  end
end
