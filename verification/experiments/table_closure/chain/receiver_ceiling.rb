# frozen_string_literal: true

require_relative "joint_readiness"

module Chain
  class ReceiverCeiling < JointReadiness
    # A source here is an availability condition. It does not assert
    # that the receiver and the result have the same type.
    def self.relax(graph, demands)
      copy = Graph.new
      graph.rows.each do |id, edges|
        calls = demands.fetch(id, [])
        index = 0
        copy.rows[id] = edges.map do |edge|
          next edge unless demands.key?(id) && edge.stop == :receiver
          slot = calls.fetch(index).first
          index += 1
          next edge unless slot
          edge.with(source: slot, stop: nil, requires: edge.requires + [:free_result])
        end
        raise "Unmatched receiver" unless index == calls.size
      end
      copy
    end

    def self.frontier(runs)
      f = Placement.new
      runs.each_with_index do |(g, missing, ids, extra, demands), i|
        f.add(i, relax(g, demands), missing, ids, writers: false, literals: true, additional: extra)
      end
      f
    end
  end
end

module Chain
  class ReceiverCeiling
    Witness = Data.define(:gain, :bits) do
      def combine(other) = Witness.new(gain + other.gain, bits | other.bits)
      def tie(other) = gain >= other.gain ? self : other
    end

    def initialize(paths)
      super(paths, {})
      @bit = components.flat_map(&:first).each_with_index.to_h { |id, i| [id, 1 << i] }
    end

    def leaf(primary, _, selected)
      Witness.new(score(primary, selected), selected.sum { @bit.fetch(_1) })
    end

    def selected(state)
      @bit.filter_map { |key, bit| key if (state.bits & bit).positive? }.to_set
    end

    # Independent least closure on the original stops. Never create a
    # result type from a receiver type. Retain every other producer.
    def self.close(graph, demands, seeds)
      known = seeds.to_set.dup
      loop do
        size = known.size
        graph.rows.each do |id, edges|
          next if known.include?(id) || edges.empty?
          next unless edges.all? { |e| !e.message && (e.literal || known.include?(e.source) ||
            (e.stop == :receiver && demands.key?(id))) }
          next unless demands.fetch(id, []).all? { |slot,| known.include?(slot) }
          known << id
        end
        return known if size == known.size
      end
    end

    def self.report(runs)
      f = frontier(runs)
      solver = new(f.ways)
      states = solver.ranges
      threshold = states.index { _1.gain >= (f.population * 2.0 / 5).round }
      base = runs.map { |g, _, _, _, demands| close(g, demands, []) }
      p population: f.population, base: f.baseline, individual: f.ways.size,
        saturation: states.index(states.last), maximum: states.last.gain
      states.each_with_index do |state, k|
        next unless [1, 2, 10, 42, 100, 247, 393, threshold, threshold&.pred, states.index(states.last)].include?(k)
        picks = solver.selected(state)
        raise "Budget exceeded" unless picks.size <= k
        realized = runs.each_with_index.flat_map do |(g, missing, ids, _, demands), i|
          seeds = picks.filter_map { |j, id| id if j == i }
          known = close(g, demands, seeds)
          (ids.grep_v(/^m:.*#initialize$/) - missing - seeds).filter_map do |id|
            [i, id] if known.include?(id) && !base[i].include?(id)
          end
        end.to_set
        expected = f.ways.filter_map do |id, paths|
          id if !picks.include?(id) && paths.any? { _1.subset?(picks) }
        end.to_set
        raise "Wrong replay" unless realized == expected && realized.size == state.gain
        p budget: k, followers: state.gain, external: picks.count { _1.last.start_with?("external:") },
          receiver_targets: realized.count { |i, id| runs[i].last.key?(id) }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::ReceiverCeiling.report(ARGV.each_slice(2).map { Chain::InnerContracts.extract(*_1) })
end
