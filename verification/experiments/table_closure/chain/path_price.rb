# frozen_string_literal: true

require_relative "anchor_cost"

module Chain
  class PathPrice < OccurrenceCut
    def receiver_request(recv, key, name)
      request = super
      messages = [name]
      request.last.times do
        recv = @values.fetch(recv) while substitute?(recv)
        messages.unshift(recv.name.to_s)
        recv = recv.receiver
      end
      request << messages
    end

    def self.gather(root, project)
      collect(root, project) { |*args| args }
    end

    def self.keys(id, index, request, shared)
      root, _, _, _, depth, messages = request
      raise "Incomplete path" unless messages.size == depth + 1
      messages.each_index.map do |j|
        key = shared ? [root, messages.take(j + 1)] : [id, index, j]
        "review:" + JSON.generate(key)
      end
    end
  end
end

module Chain
  class PathPrice
    def self.pair(graph, ids, extra, demands, missing, field)
      targets = ids.grep_v(/^m:.*#initialize$/) - missing - [field]
      projected = InputCut.project(graph, ids + extra.to_a, Set.new, demands)
      proofs = Supports.solve(projected, extra | [field], literals: true)
      pairs = proofs.slice(*targets).select { |_, paths| paths.all? { _1.include?(field) } }
      counts = pairs.values.flatten.select { _1.size == 2 }.tally
      keys = counts.max_by(&:last).first
      [keys, pairs.select { |_, paths| paths.include?(keys) }.keys.to_set]
    end

    def self.priced(graph, ids, extra, demands, shared)
      projected = InputCut.project(graph, ids + extra.to_a, Set.new, demands)
      fees = Set.new
      demands.each do |id, calls|
        calls.each_with_index do |request, i|
          keys(id, i, request, shared).each do |fee|
            projected.add(fee, :review, stop: :outside) if fees.add?(fee)
            projected.add(id, :gate, source: fee)
          end
        end
      end
      [projected, fees]
    end

    def self.replay(graph, demands, selected, shared)
      gated = demands.select do |id, calls|
        calls.each_with_index.all? { |req, i| keys(id, i, req, shared).all? { selected.include?(_1) } }
      end
      ReceiverCeiling.close(graph, gated, selected)
    end

    def self.report(runs)
      (app, field), = AnchorCost.best(runs)
      _, _, graph, ids, extra, demands, missing = runs.fetch(app)
      pair, targets = self.pair(graph, ids, extra, demands, missing, field)
      prior = Placement.new
      prior.add(app, graph, missing, ids, writers: false, literals: true)
      original = Residual.new(prior.ways)
      seeds = original.selected(original.ranges.fetch(2))
      previous = prior.ways.filter_map do |key, sets|
        key.last if !seeds.include?(key) && sets.any? { _1.subset?(seeds) }
      end.to_set
      [false, true].each do |shared|
        projected, fees = priced(graph, ids, extra, demands, shared)
        proofs = Supports.solve(projected, fees | pair, literals: true)
        paths = proofs.slice(*targets.to_a).transform_values do |sets|
          raise "Missing pair" unless sets.one? && pair.subset?(sets.first)
          [sets.first - pair]
        end
        p shared: shared, targets: targets.size, sizes: paths.values.flatten.map(&:size).tally,
          fees: paths.values.flatten.reduce(Set.new, :|).size
        solver = Residual.new(paths)
        states = solver.ranges
        states.each_with_index do |state, k|
          paid = solver.selected(state)
          selection = paid | pair
          actual = replay(graph, demands, selection, shared) - replay(graph, demands, selection - [field], shared)
          reached = actual & targets
          expected = paths.select { |_, sets| sets.first.subset?(paid) }.keys.to_set
          raise "Bad path witness" unless reached == expected && state.gain == reached.size && paid.size <= k
          p prior: previous.size, overlap: (previous & reached).size, equal: previous == reached if k == 1
        end
        p marginal: states.map(&:gain)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::PathPrice.report(ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) })
end
