# frozen_string_literal: true

require_relative "input_cut"

module Chain
  class CategoryCut
    attr_reader :names, :cycles, :population, :costs

    def initialize(graphs)
      @graphs = graphs
      @names = graphs.flat_map { _1.rows.values.flatten.filter_map(&:stop) }.uniq.sort
      @bits = names.each_with_index.to_h { |reason, i| [reason, 1 << i] }
      @population = graphs.sum { _1.rows.size }
      @cycles = []
      @baselines = Array.new(1 << names.size, 0)
      resolved = Array.new(1 << names.size, 0)
      graphs.each do |g|
        deps = Minimum.new(g).inputs
        needs = g.rows.transform_values { |edges| edges.filter_map(&:stop).uniq.sum { @bits.fetch(_1) } }
        # In this conjunctive model an acyclic proof requires every
        # stop in its transitive dependencies. Cycles never self-start.
        roots = {}
        loop do
          before = roots.size
          deps.each do |id, inputs|
            next if roots.key?(id) || !inputs.all? { roots.key?(_1) }
            roots[id] = inputs.reduce(needs.fetch(id)) { |mask, key| mask | roots.fetch(key) }
          end
          break if roots.size == before
        end
        roots.each_value { @baselines[_1] += 1 }
        needs.each_value { |mask| resolved[mask] += 1 }
        components = TSort.strongly_connected_components(deps.method(:each_key),
          ->(id, &block) { deps.fetch(id).each(&block) })
        components.each do |ids|
          next if ids.one? && !deps.fetch(ids.first).include?(ids.first)
          raise "Expected a simple cycle" unless ids.all? { |id| (deps.fetch(id) & ids).size == 1 }
          # An unresolved member already breaks this cycle. When all
          # members are released, one additional decision becomes necessary.
          mask = ids.reduce(0) { |bits, id| bits | needs.fetch(id) }
          cycles << mask
          resolved[mask] -= 1
        end
      end
      @bits.each_value do |bit|
        resolved.each_index { |i| resolved[i] += resolved[i ^ bit] if (i & bit).positive? }
        @baselines.each_index { |i| @baselines[i] += @baselines[i ^ bit] if (i & bit).positive? }
      end
      @costs = resolved.map { |n| population - n }
    end

    def decode(mask)
      names.select { |reason| (mask & @bits.fetch(reason)).positive? }
    end

    def replay(mask)
      count = 0
      baseline = 0
      @graphs.each do |g|
        copy = Graph.new
        g.rows.each do |key, edges|
          copy.rows[key] = edges.map do |e|
            e.stop && (mask & @bits.fetch(e.stop)).positive? ? e.with(stop: nil, literal: :granted) : e
          end
        end
        b = Minimum.new(copy).bounds
        raise "Inexact replay" unless b[:lower] == b[:upper] && b[:left].zero?
        count += b[:upper]
        baseline += b[:structural_base]
      end
      raise "Cut mismatch" unless count == costs.fetch(mask)
      raise "Baseline mismatch" unless baseline == @baselines.fetch(mask)
      [baseline, population - count - baseline]
    end

    def followers(mask) = population - costs.fetch(mask) - @baselines.fetch(mask)

    def report
      budget = population / 10
      feasible = costs.each_index.select { costs[_1] <= budget }
      [costs.each_index.max_by { followers(_1) }, feasible.max_by { followers(_1) }].compact.each { replay(_1) }
      p feasible: feasible.size, maximum_followers: costs.each_index.map { followers(_1) }.max,
        feasible_followers: feasible.map { followers(_1) }.minmax
      costs.each_index.group_by { _1.digits(2).sum }.sort.each do |k, masks|
        winner = masks.min_by { costs[_1] }
        ok = masks.select { costs[_1] <= budget }
        base, following = replay(winner)
        p size: k, cost: costs[winner], feasible: ok.size, base: base, following: following,
          cycles: cycles.count { |need| (need & winner) == need },
          chosen: decode(winner), necessary: ok.empty? ? [] : decode(ok.reduce(:&))
      end
    end

    def self.load(runs)
      new(runs.map { |g, _, ids, extra, demands| InputCut.project(g, ids, extra, demands) })
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::CategoryCut.load(ARGV.each_slice(2).map { Chain::ReceiverRoots.extract(*_1) }).report
end
