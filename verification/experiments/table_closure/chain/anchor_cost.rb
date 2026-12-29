# frozen_string_literal: true

require_relative "residual"

module Chain
  class AnchorCost
    def self.load(root, project)
      OccurrenceCut.collect(root, project) { |*args| args }
    end

    def self.best(runs)
      f = Placement.new
      runs.each_with_index do |(g, options), i|
        q = OccurrenceCut.relaxation(g, options, nil)
        f.add(i, q, [], q.rows.keys, writers: false, literals: true)
      end
      solver = Residual.new(f.ways)
      state = solver.ranges.fetch(1)
      raise "No singleton" unless solver.selected(state).size == 1
      [solver.selected(state).first, state.gain]
    end

    def self.trace(q, id, extra, targets)
      proofs = Supports.solve(q, extra | [id], literals: true)
      used = proofs.slice(*targets).select do |key, paths|
        key != id && paths.any? { _1.include?(id) } && paths.all? { _1.include?(id) }
      end
      f = Placement.new
      fixed = used.select { |_, paths| paths.include?(Set[id]) }
      (used.keys - fixed.keys).each { |k| f.ways[k] = used.fetch(k).map { _1 - [id] } }
      exact, _, picks = f.curves
      model = Minimum.new(q)
      picks.each_with_index do |paid, k|
        extra_gain = (model.close(paid + [id]) - model.close(paid) - [id]) & targets.to_set
        raise "Marginal mismatch" unless extra_gain.size == fixed.size + exact[k]
      end
      { marginal: exact.map { _1 + fixed.size }, contracts: picks.last.size,
        proof_sizes: used.values.flatten.map(&:size).tally }
    end

    def self.report(runs)
      (index, id), gain = best(runs)
      _, options, graph, ids, extra, demands, missing = runs.fetch(index)
      targets = ids.grep_v(/^m:.*#initialize$/) - missing
      p kind: id[0], maximum: gain
      [false, true].each do |receivers|
        projected = InputCut.project(graph, ids + extra.to_a, Set.new, receivers ? demands : {})
        [[], nil].each do |roles|
          # Only attach occurrences on the same projected stops seen by the scanner.
          next if !receivers && roles.nil?
          q = roles == [] ? projected : OccurrenceCut.relaxation(projected, options.merge(extra.to_h { [_1, [{}]] }), roles)
          p receivers: receivers, occurrences: roles.nil?, result: trace(q, id, extra, targets)
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::AnchorCost.report(ARGV.each_slice(2).map { Chain::AnchorCost.load(*_1) })
end
