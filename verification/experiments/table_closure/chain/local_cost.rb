# frozen_string_literal: true

require_relative "premise_sweep"

module Chain
  class LocalCost < Frontier
    def self.gate(id)
      "check:#{id}"
    end

    def self.gates(id, edges)
      edges.any? { _1.requires.include?(:dispatch) } ? [gate(id)] : []
    end

    def self.charged(graph, missing, original)
      # Conditional baseline contracts are held fixed and already paid.
      base = Replay.evaluate(graph, []).keys.to_set
      copy = Graph.new
      copy.rows.merge!(graph.rows.transform_values(&:dup))
      checks = []
      graph.rows.each do |id, edges|
        next if base.include?(id) || edges.empty? || edges.any? { _1.stop || _1.message }
        gates(id, edges).each do |fee|
          raise "Conflicting gate" if graph.rows.key?(fee)
          unless copy.rows.key?(fee)
            copy.add(fee, :check, stop: :pending)
            checks << fee
          end
          copy.add(id, :condition, source: fee)
        end
      end
      [copy, missing, original + checks]
    end

    def initialize(runs)
      super()
      @runs = runs
      @bases = runs.map { |graph,| Replay.evaluate(graph, []).keys.to_set }
      runs.each_with_index do |args, i|
        graph, missing, ids = self.class.charged(*args)
        add(i, graph, missing, ids, writers: false, literals: true)
        @population -= ids.size - args.last.size
      end
    end

    # Independent replay blocks unreviewed equations without adding
    # synthetic tags to the symbolic union.
    def replay(selected)
      @runs.each_with_index.sum do |(graph, missing, original), i|
        local = selected.filter_map { |app, id| id if app == i }
        checks, seeds = local.partition { _1.start_with?("check:") }
        base = @bases[i]
        cut = Graph.new
        graph.rows.each do |id, edges|
          if !base.include?(id) && edges.none? { _1.stop || _1.message } &&
             !(self.class.gates(id, edges) - checks).empty?
            cut.add(id, :blocked, stop: :pending)
          else
            cut.rows[id] = edges
          end
        end
        reached = Replay.evaluate(cut, seeds).keys
        ((reached & original) - missing - base.to_a - seeds).grep_v(/^m:.*#initialize$/).size
      end
    end

    # Bounds on paid checks among all best sets of minimum total cost.
    def fee_range(limit)
      dp = [[0, 0, 0]]
      components.each do |keys, rows|
        options = (0..[keys.size, limit].min).map do |n|
          best = -1
          low = high = 0
          keys.combination(n) do |set|
            gain = score(rows, set.to_set)
            next if gain < best
            checks = set.count { _1.last.start_with?("check:") }
            if gain > best
              best = gain
              low = high = checks
            else
              low = [low, checks].min
              high = [high, checks].max
            end
          end
          [best, low, high]
        end
        dp = (0..[limit, dp.size + options.size - 2].min).map do |k|
          trials = ([0, k - dp.size + 1].max..[k, options.size - 1].min).map do |i|
            dp[k - i].zip(options[i]).map(&:sum)
          end
          gain = trials.map(&:first).max
          winners = trials.select { _1.first == gain }
          [gain, winners.map { _1[1] }.min, winners.map(&:last).max]
        end
      end
      dp.max_by(&:first)
    end

    def report
      exact, greedy, picks = curves
      p population: population, base: baseline, targets: ways.size
      p checks_at_anchor: fee_range(PremiseSweep.new(@runs).anchor.size), checks_at_tenth: fee_range(population / 10)
      puts "budget,followers,positive_greedy,decisions,checks"
      picks.each_with_index do |selection, k|
        raise "Replay disagreement" unless replay(selection) == exact[k]
        fees = selection.count { _1.last.start_with?("check:") }
        puts [k, exact[k], greedy[k] || greedy.last, selection.size - fees, fees].join(",")
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::LocalCost.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) }).report
end
