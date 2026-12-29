# frozen_string_literal: true

require_relative "placement"

module Chain
  class Priorities < Placement
    # Maximize weighted reach, then unweighted reach, then minimize cost.
    # The radix exceeds the total possible number of distinct followers.
    def weighted(mask, weights)
      radix = ways.size + 1
      span(mask) do |rows, selected|
        rows.sum do |key, paths|
          next 0 if selected.include?(key) || paths.none? { _1.subset?(selected) }
          weights.fetch(key.last[0]) * radix + 1
        end
      end
    end

    def self.load(runs)
      f = new
      runs.each_with_index do |run, i|
        graph, missing, ids, extra = ExternalInputs.expand(*run)
        f.add(i, graph, missing, ids, writers: false, literals: true, additional: extra)
      end
      f
    end

    def report(refs, individual: false)
      mask = ways.keys.select { |i, id| refs.fetch(i).dig(id, 0) == :untyped }.to_set
      p by_kind: ways.keys.map { _1.last[0] }.tally, untyped: mask.map { _1.last[0] }.tally
      r = ways.size + 1
      policies = [[1, 1, 1], [4, 1, 1], [1, 4, 1], [1, 1, 4], [1, 4, 4], [0, 1, 1],
                  [r, r + 1, r + 1], [r, r + 1, r], [r, r, r + 1]]
      policies = policies.values_at(0, 4, 6) if individual
      budgets = individual ? [2, 10, population / 100, population / 10] : [2, 10, 42, 100, 247, 393]
      policies.each do |values|
        weights = %w[m p v].zip(values).to_h
        states = weighted(mask, weights)
        p weights: values, budgets: budgets.to_h { |k|
          s = states[k] || states.last
          [k, [s.gain % (ways.size + 1), s.low, s.high]]
        }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  individual = ARGV.first == "--individual"
  ARGV.shift if individual
  runs = ARGV.each_slice(2).map { Chain::ExternalInputs.load(*_1) }
  refs = ARGV.each_slice(2).map { |_, project| inventory(project) }
  if individual
    runs.each_with_index { |run, i| Chain::Priorities.load([run]).report([refs[i]], individual: true) }
  else
    Chain::Priorities.load(runs).report(refs)
  end
end
