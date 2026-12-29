# frozen_string_literal: true

require_relative "path_price"
require_relative "prefix"

module Chain
  class PaidCurve < Prefix
    def initialize(runs, shared)
      super()
      @runs = runs
      @shared = shared
      @kinds = {}
      runs.each_with_index do |(_, _, graph, ids, extra, demands, missing), i|
        priced, fees = PathPrice.priced(graph, ids, extra, demands, shared)
        add(i, priced, missing, ids, writers: false, literals: true, additional: extra | fees)
        extra.each { |id| @kinds[[i, id]] = :external }
        fees.each { |id| @kinds[[i, id]] = :review }
      end
    end

    def kind(key) = @kinds.fetch(key, :slot)

    def check(inputs, expected)
      actual = Set.new
      @runs.each_with_index do |(_, _, graph, ids, _, demands, missing), i|
        picked = inputs.filter_map { |index, id| id if index == i }.to_set
        targets = ids.grep_v(/^m:.*#initialize$/) - missing
        known = PathPrice.replay(graph, demands, picked, @shared)
        base = PathPrice.replay(graph, demands, [], @shared)
        ((known - base - picked) & targets).each { |id| actual << [i, id] }
      end
      predicted = ways.filter_map { |id, paths| id if !inputs.include?(id) && paths.any? { _1.subset?(inputs) } }
      raise "Replay mismatch" unless actual == predicted.to_set && actual.size == expected
      inputs.map { @kinds.fetch(_1, :slot) }.tally
    end

    def report
      solver = Residual.new(ways)
      states = solver.ranges
      greedy = order(1)
      selected = Set.new
      sequential = [0] + greedy.map { |key| score(ways, selected.add(key)) }
      limit = population / 10
      threshold = states.index { _1.gain * 5 >= population * 2 }
      saturation = states.index { _1.gain == states.last.gain }
      warn({ shared: @shared, population: population, baseline: baseline, threshold: threshold,
             saturation: saturation, greedy_stop: greedy.size }.inspect)
      checkpoints = [0, 1, 2, limit, threshold, saturation]
      (0..[saturation, greedy.size, limit].max).each do |k|
        state = states[k] || states.last
        gain = sequential[k] || sequential.last
        raise "Exceeded optimum" if gain > state.gain
        if checkpoints.include?(k)
          inputs = solver.selected(state)
          raise "Over budget" if inputs.size > k
          warn [k, state.gain, gain, check(inputs, state.gain), check(greedy.take(k).to_set, gain)].inspect
        end
        puts [@shared, k, state.gain, gain].join(",")
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  puts "shared,k,optimal,greedy"
  [false, true].each { |shared| Chain::PaidCurve.new(runs, shared).report }
end
