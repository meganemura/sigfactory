# frozen_string_literal: true

require_relative "paid_curve"

module Chain
  class JointGain
    def self.measure(rows, intent)
      any = all = reached = joint = 0
      rows.each do |target, paths|
        any += 1 if paths.any? { intent.subset?(_1) }
        all += 1 if paths.all? { intent.subset?(_1) }
        next if intent.include?(target)
        reached += 1 if paths.any? { _1.subset?(intent) }
        # Minimal proofs form an antichain. Equality excludes every
        # proper subset, even when other incomparable proofs exist.
        joint += 1 if paths.include?(intent)
      end
      [intent.size, any, all, reached, joint]
    end

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      results = {}
      f.components.each do |_, rows|
        local = Frontier.new
        local.ways.merge!(rows)
        local.closed.each do |intent, n, gain|
          next if intent.size < 2 || n < 2
          values = measure(rows, intent)
          raise "Support mismatch" unless values[1] == n && values[3] == gain
          results[intent] = values
        end
      end
      exact = f.ways.values.flatten.tally.select { |s,n| s.size >= 2 && n >= 2 }
      raise "Missing joint intent" unless exact == results.transform_values(&:last).select { |_, n| n >= 2 }
      p shared: shared, closed: results.size, mandatory: results.values.count { _1[2] >= 2 },
        joint: exact.size, no_joint: results.values.count { _1.last.zero? }
      (app, field), = AnchorCost.best(runs)
      _, _, graph, ids, _, _, missing = runs.fetch(app)
      prior = Placement.new
      prior.add(app, graph, missing, ids, writers: false, literals: true)
      original = Residual.new(prior.ways)
      seeds = original.selected(original.ranges.fetch(2))
      old = prior.ways.select { |id, ways| !seeds.include?(id) && ways.any? { _1.subset?(seeds) } }.keys.to_set
      raise "Different pair" unless seeds.include?([app, field]) && exact.fetch(seeds) == exact.values.max
      exact.each do |intent, n|
        next unless n == exact.values.max
        joint = f.ways.select { |_, paths| paths.include?(intent) }.keys.to_set
        raise "Different followers" unless joint == old
      end
      (1..4).each do |i|
        best = results.values.map { _1[i] }.max
        winners = results.select { |_, v| v[i] == best }
        winners.each do |intent, v|
          f.check(intent, v[3])
          reached = f.ways.select { |id, paths| !intent.include?(id) && paths.any? { _1.subset?(intent) } }
          unique = reached.count { |_, paths| intent.all? { |key| paths.none? { _1.subset?(intent - [key]) } } }
          raise "Deletion mismatch" unless unique == v.last
        end
        p metric: i, winners: winners.map { |s,v| [v, s.map { f.kind(_1) }.tally] }.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::JointGain.report(runs, shared) }
end
