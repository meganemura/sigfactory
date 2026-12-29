# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class GuardTable
    attr_reader :values,:leaks,:sources,:rounds,:removed

    def initialize(row)
      graph,ids,_,_,missing = row
      @targets = ids.grep_v(/^m:.*#initialize$/).to_set - missing
      @sources = {}
      @values = {}
      @leaks = Hash.new(0)
      @targets.each do |id|
        @values[id] = Set.new
        @sources[id] = Set.new
        edges = graph.rows.fetch(id,[]).reject { |e| e.kind == :gate }
        @leaks[id] += 1 if edges.empty?
        edges.each do |edge|
          if edge.literal && Graph.exact?(edge.literal)
            @values[id] << edge.literal
          elsif @targets.include?(edge.source) && !edge.message && !edge.requires.include?(:free_result)
            @sources[id] << edge.source
          else
            @leaks[id] += 1
          end
        end
      end
    end

    def propagate
      # Only forward value-preserving links anchor hypotheses.
      loop do
        before = values.values.sum(&:size)
        sources.each { |id,deps| deps.each { |dep| values[id].merge(values.fetch(dep)) } }
        break if values.values.sum(&:size) == before
      end
      self
    end

    def solve(max_classes: 1)
      raise ArgumentError unless max_classes.positive?
      propagate
      # Single nominal class plus optional nil, or boolean plus optional nil.
      @rounds = 0
      @removed = 0
      loop do
        reject = values.filter_map do |id,types|
          names = types - %w[nil true false bool]
          bool = types.intersect?(Set["true","false","bool"])
          id if types.empty? || names.size + (bool ? 1 : 0) > max_classes || sources[id].any? { |key| !values.key?(key) }
        end
        break if reject.empty?
        @rounds += 1
        @removed += reject.size
        reject.each { |id| values.delete(id) }
      end
      self
    end

    def guards
      values.keys.select { |id| leaks[id].positive? }
    end

    def support
      # A check protects a logical slot on every incoming unknown path.
      # Follow transitive use including joins, with cycles visited once.
      users = Hash.new { |h,k| h[k] = [] }
      values.each_key { |id| sources[id].each { |dep| users[dep] << id } }
      guards.to_h do |id|
        reached = Set[id]
        queue = [id]
        queue.each { |key| users[key].each { |user| queue << user if reached.add?(user) } }
        [id,reached]
      end
    end

    def self.report(data)
      tables = data.map { |row| new(row).solve }
      supported = tables.map(&:support)
      p candidates: tables.sum { |t| t.values.size }, removed: tables.sum(&:removed),
        rounds: tables.map(&:rounds), guards: tables.sum { |t| t.guards.size },
        open_inputs: tables.sum { |t| t.guards.sum { |key| t.leaks[key] } },
        reachable: supported.sum { |s| s.values.reduce(Set.new,:|).size },
        sizes: supported.flat_map { |s| s.values.map(&:size) }.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::GuardTable.report(data)
end
