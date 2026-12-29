# frozen_string_literal: true

require_relative "path_price"

module Chain
  class Upstream
    def self.proofs(g, targets, excluded)
      seen = targets.dup
      loop do
        size = seen.size
        seen.merge(seen.flat_map { |id| g.rows.fetch(id).filter_map(&:source) })
        break if size == seen.size
      end
      sub = Graph.new
      sub.rows.merge!(g.rows.slice(*seen.to_a))
      choices = seen - excluded - targets
      Supports.solve(sub, choices, literals: true).slice(*targets.to_a)
    end

    def self.covers(paths)
      paths.values.reduce([Set.new]) do |plans, alternatives|
        Supports.minimal(plans.product(alternatives).map { |a, b| a | b })
      end
    end

    def self.analyze(run, field, shared)
      _, _, graph, ids, extra, demands, missing = run
      pair, targets = PathPrice.pair(graph, ids, extra, demands, missing, field)
      projected, fees = PathPrice.priced(graph, ids, extra, demands, shared)
      paths = proofs(projected, targets, missing)
      plans = covers(paths)
      raise "No complete plan" if plans.empty?
      solver = Residual.new(paths)
      curve = solver.ranges
      cost = curve.index { _1.gain == targets.size }
      raise "Wrong minimum" unless cost == plans.map(&:size).min
      verify = lambda do |selected|
        raise "Selected target" if selected.intersect?(targets)
        PathPrice.replay(graph, demands, selected, shared) & targets
      end
      plans.each do |selected|
        raise "Incomplete" unless verify.call(selected) == targets
        selected.each do |id|
          raise "Redundant input" if verify.call(selected - [id]) == targets
        end
      end
      curve.take(cost + 1).each_with_index do |state, k|
        inputs = solver.selected(state)
        predicted = paths.select { |_, ways| ways.any? { _1.subset?(inputs) } }.keys.to_set
        raise "Wrong witness" unless inputs.size <= k && verify.call(inputs) == predicted && predicted.size == state.gain
      end
      mandatory = plans.reduce(:&)
      best = plans.select { _1.size == cost }
      keys = best.first - fees - extra
      prior = Placement.new
      prior.add(0, graph, missing, ids, writers: false, literals: true)
      original = Residual.new(prior.ways)
      seeds = original.selected(original.ranges.fetch(2)).map(&:last).to_set
      raise "Different writers" unless best.all? { |plan| plan - fees - extra == seeds }
      raise "Missing target" unless paths.keys.to_set == targets
      { shared: shared, alternatives: paths.values.map(&:size).tally, costs: plans.map(&:size).tally,
        mandatory: mandatory.size, common_reviews: (mandatory & fees).size,
        best_slots: keys.map { _1[0] }.tally, fixed_field: mandatory.include?(field),
        fixed_partner: (mandatory & pair & extra).size, from_slots: verify.call(keys).size,
        curve: curve.take(cost + 1).map(&:gain) }
    end

    def self.report(runs)
      (app, field), = AnchorCost.best(runs)
      [false, true].each { |shared| p analyze(runs[app], field, shared) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::Upstream.report(ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) })
end
