# frozen_string_literal: true

require_relative "external_inputs"

module Chain
  class Placement < Choices
    RangeScore = Data.define(:gain, :low, :high) do
      def combine(other)
        RangeScore.new(gain + other.gain, low + other.low, high + other.high)
      end

      def tie(other)
        return self if gain > other.gain
        return other if gain < other.gain
        RangeScore.new(gain, [low, other.low].min, [high, other.high].max)
      end
    end

    # Preserve every outcome tied on total gain and smallest cost.
    # The audit mask affects only the extrema recorded within a tie.
    def span(mask)
      dp = [RangeScore.new(0, 0, 0)]
      components.each do |keys, rows|
        marked = rows.select { |id, _| mask.include?(id) }
        local = (0..keys.size).map do |n|
          keys.combination(n).map do |set|
            selected = set.to_set
            bonus = score(marked, selected)
            gain = block_given? ? yield(rows, selected) : score(rows, selected)
            RangeScore.new(gain, bonus, bonus)
          end.reduce(:tie)
        end
        local = local.take(local.index(local.max_by(&:gain)) + 1)
        dp = (0..dp.size + local.size - 2).map do |k|
          ([0, k - dp.size + 1].max..[k, local.size - 1].min).map do |j|
            dp[k - j].combine(local[j])
          end.reduce(:tie)
        end
      end
      prior = dp.first
      dp.map do |s|
        prior = s if s.gain > prior.gain
        prior
      end
    end

    def self.audit(runs, refs, external:)
      f = new
      labels = {}
      baseline = []
      runs.each_with_index do |run, i|
        graph, missing, ids, extra = external ? ExternalInputs.expand(*run) : run.take(3)
        f.add(i, graph, missing, ids, writers: false, literals: true, additional: extra || [])
        targets = ids.grep_v(/^m:.*#initialize$/)
        targets.each { |id| labels[[i, id]] = refs.fetch(i).dig(id, 0) || :absent }
        baseline.concat(((Replay.evaluate(graph, []).keys & targets) - missing).map { |id| [i, id] })
      end
      raise "Wrong baseline" unless baseline.size == f.baseline
      mask = labels.select { |_, value| value == :untyped }.keys.to_set
      states = f.span(mask)
      exact, _, picks = f.curves
      raise "Changed optimum" unless states.map(&:gain) == exact
      p external: external, population: labels.values.tally, baseline: labels.values_at(*baseline).tally,
        possible: labels.values_at(*f.ways.keys).tally
      [1, 2, 10, 42, 100, 247, 393, states.size - 1].uniq.each do |k|
        s = states[k] || states.last
        chosen = (picks[k] || picks.last).to_set
        by_status = f.ways.filter_map do |id, paths|
          labels.fetch(id) if !chosen.include?(id) && paths.any? { _1.subset?(chosen) }
        end.tally
        raise "Wrong audit" unless (s.low..s.high).cover?(by_status.fetch(:untyped, 0))
        p budget: k, total: s.gain, untyped: [s.low, s.high], witness: by_status
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ExternalInputs.load(*_1) }
  refs = ARGV.each_slice(2).map { |_, project| inventory(project) }
  [false, true].each { |external| Chain::Placement.audit(runs, refs, external: external) }
end
