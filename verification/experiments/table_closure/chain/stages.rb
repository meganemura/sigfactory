# frozen_string_literal: true

require_relative "choices"
require_relative "exits"

module Chain
  module Stages
    module_function

    def load(root, project)
      Supports.load(root, project) do |scan, modules|
        ext = Exits.new.initialize_mode([:branch, :short_circuit] + Combination::RULES)
        ext.defs.merge!(scan.defs)
        ext.build
        graphs = { original: scan.graph, binding: ext.graph, exits: ext.exits }
        graphs.transform_values do |g|
          raise "Changed population" unless g.rows.keys.to_set == scan.graph.rows.keys.to_set
          raise "Mixed producer" if g.rows.values.flatten.any? { _1.literal && _1.source }
          Supports.stitch(g, scan.slots, modules)
        end
      end
    end

    def measure(runs, original = nil)
      f = Choices.new
      runs.each_with_index { |args, i| f.add(i, *args, writers: false, literals: true) }
      exact, greedy, picks = f.curves
      anchor = original || picks
      pivot = exact.each_index.max_by { |k| exact[k] - k }
      print_at = [1, 2, 10, 42, 100, 247, pivot, exact.size - 1, f.population / 10].uniq.sort
      p population: f.population, base: f.baseline, targets: f.ways.size, pivot: pivot,
        alternatives: f.ways.values.map(&:size).tally, saturation: exact.size - 1
      print_at.each do |k|
        prior = (anchor[k] || anchor.last).to_set
        p budget: k, optimal: exact[k] || exact.last, greedy: greedy[k] || greedy.last,
          old_choices: f.score(f.ways, prior), common: (prior & (picks[k] || picks.last)).size
      end
      p replay: Replay.verify(runs, f)
      picks
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::Stages.load(*_1) }
  original = nil
  runs.first.each_key do |stage|
    p stage
    picks = Chain::Stages.measure(runs.map { _1.fetch(stage) }, original)
    original ||= picks
  end
end
