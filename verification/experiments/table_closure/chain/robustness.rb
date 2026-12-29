# frozen_string_literal: true

require_relative "prefix"

module Chain
  class Robustness < Prefix
    def subset(&block)
      copy = self.class.new
      copy.ways.merge!(ways.select(&block))
      copy
    end

    def omit_winners
      winners = curves.last.fetch(2).to_set
      subset { |id, paths| winners.include?(id) || paths.none? { _1.subset?(winners) } }
    end

    # Independent local greedy traces can be merged by next marginal gain.
    # Explore every tie inside a component, then sum terminal extrema.
    def endpoints(keys, rows, width, chosen = Set.new, memo = {})
      memo[chosen] ||= begin
        before = score(rows, chosen)
        left = keys - chosen.to_a
        options = (1..[width, left.size].min).flat_map do |n|
          left.combination(n).filter_map do |batch|
            after = chosen | batch
            gain = score(rows, after) - before
            [Rational(gain, n), after] if gain.positive?
          end
        end
        if options.empty?
          [before, before]
        else
          best = options.map(&:first).max
          bounds = options.filter_map { |d, after| endpoints(keys, rows, width, after, memo) if d == best }
          [bounds.map(&:first).min, bounds.map(&:last).max]
        end
      end
    end

    def measure
      exact, greedy = curves
      blocks = components
      seq = order(2)
      ranges = [1, 2].map do |width|
        blocks.map { |keys, rows| endpoints(keys, rows, width) }.transpose.map(&:sum)
      end
      k = greedy.size - 1
      differences = greedy.each_index.map { |i| score(ways, seq.take(i).to_set) - greedy[i] }
      { delta: differences.minmax, two: exact[2], budget: k, matched: [greedy.last, score(ways, seq.take(k).to_set), exact[k] || exact.last],
        terminal: [greedy.last, score(ways, seq.to_set), exact.last], ranges: ranges }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  all = Chain::Robustness.new
  ARGV.each_slice(2).with_index do |pair, i|
    all.add(i, *Chain::Supports.load(*pair), writers: false, literals: true)
    p all.subset { |(app, _), _| app == i }.measure
  end
  p full: all.measure, omitted: all.omit_winners.measure
end
