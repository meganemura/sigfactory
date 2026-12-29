# frozen_string_literal: true

require_relative "category_cut"
require_relative "occurrence_cut"

module Chain
  class RemainingKinds
    def self.summary(cut, budget)
      ok = cut.costs.each_index.select { cut.costs[_1] <= budget }
      raise "No feasible set" if ok.empty?
      width = ok.map(&:bit_count).min
      smallest = ok.select { _1.bit_count == width }
      best = ok.max_by { cut.followers(_1) }
      previous = cut.costs.each_index.select { _1.bit_count < width }.map { cut.costs[_1] }.min
      { feasible: ok.size, width: width, count: smallest.size, required: cut.decode(smallest.reduce(:&)),
        always: cut.decode(ok.reduce(:&)), fewer_minimum: previous,
        minimum_range: smallest.map { cut.costs[_1] }.minmax, best_split: cut.replay(best) }
    end

    def self.report(runs)
      graphs = runs.map { |g,o| OccurrenceCut.relaxation(g, o, nil) }
      forced = graphs.flat_map do |g|
        Minimum.new(g).forced.map { |id| g.rows.fetch(id).filter_map(&:stop).uniq.sort }
      end
      cut = CategoryCut.new(graphs)
      budget = cut.population / 10
      p forced: forced.size, required_releases: forced.size - budget, minimum: cut.costs.first,
        after_mentions: cut.replay(0), single: forced.select(&:one?).map(&:first).tally
      p summary(cut, budget)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::RemainingKinds.report(ARGV.each_slice(2).map { Chain::OccurrenceCut.collect(*_1) })
end
