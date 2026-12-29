# frozen_string_literal: true

require_relative "choices"

module Chain
  class PremiseSweep
    def initialize(runs)
      @runs = runs
    end

    def scenarios
      @runs.flat_map { |g,| g.rows.values.flatten.flat_map(&:requires) }.uniq.sort
    end

    # Withholding a premise blocks the entire equation. Removing only
    # the offending input would incorrectly weaken a conjunction.
    def frontier(without = [])
      f = Choices.new
      @runs.each_with_index do |(graph, missing, original), i|
        cut = Graph.new
        graph.rows.each do |id, edges|
          if edges.any? { |e| e.requires.intersect?(without) }
            cut.add(id, :blocked, stop: :withheld)
          else
            cut.rows[id] = edges
          end
        end
        f.add(i, cut, missing, original, writers: false, literals: true)
      end
      f
    end

    def anchor
      bits, states = frontier.optimal
      cost, s = states.max_by { |k, state| state.gain - k }
      raise "Ambiguous anchor" unless s.count == 1
      seeds = bits.keys.select { (bits.fetch(_1) & s.must).positive? }.to_set
      raise "Missing decisions" unless seeds.size == cost
      seeds
    end

    def compare(f, seeds)
      bits, states = f.optimal
      cost, state = states[seeds.size] || states.last
      required = bits.keys.select { (bits.fetch(_1) & state.must).positive? }.to_set
      { base: f.baseline, fixed: f.score(f.ways, seeds), best: state.gain,
        cost: cost, retained: (required & seeds).size, forced: required.size }
    end

    def report
      seeds = anchor
      [[], *scenarios.map { [_1] }, scenarios].each do |cut|
        p without: cut, result: compare(frontier(cut), seeds)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::PremiseSweep.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) }).report
end
