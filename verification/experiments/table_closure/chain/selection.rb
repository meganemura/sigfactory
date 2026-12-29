# frozen_string_literal: true

require_relative "unseen"
require_relative "cover"

module Chain
  class Panel < Unseen
    def projection(options)
      options
    end

    def self.load(roots)
      graphs = { projection: {}, wide: {} }
      roots.each_with_index do |root, index|
        scan = new.initialize_mode([:branch, :short_circuit] + Combination::RULES)
        scan.scan(Prism.parse(Input.read(root)).value)
        scan.build
        result = scan.candidates
        yield index, scan if block_given?
        graphs.each do |name, graph|
          result.fetch(name).each do |id, deps|
            graph[[index, id]] = deps.map { |dep| [index, dep] }
          end
        end
      end
      graphs
    end
  end

  class Selection
    def initialize(inputs)
      @inputs = inputs
      @outputs = inputs.keys.to_h { [_1, []] }
      inputs.each { |target, deps| deps.each { @outputs.fetch(_1) << target } }
      @choices = @outputs.keys.reject { @outputs.fetch(_1).empty? }
    end

    def expand(seeds, known, every)
      added = seeds.reject { known.include?(_1) }.to_set
      queue = added.to_a
      queue.each do |id|
        @outputs.fetch(id).each do |target|
          next if added.include?(target) || known.include?(target)
          next if every && !@inputs.fetch(target).all? { added.include?(_1) || known.include?(_1) }
          added << target
          queue << target
        end
      end
      added
    end

    # Charge each hot target once, then bound each seed's remaining
    # reach by a threshold plus its own excess over that threshold.
    def dual(limit, threshold)
      sets = @choices.map { |id| expand([id], Set.new, false) }
      counts = Hash.new(0)
      reverse = Hash.new { |h, id| h[id] = [] }
      sets.each_with_index do |xs, i|
        next if xs.size <= threshold
        xs.each do |id|
          counts[id] += 1
          reverse[id] << i
        end
      end
      hot = 0
      loop do
        id, count = counts.max_by(&:last)
        break unless count && count > 1
        hot += 1
        reverse.fetch(id).each do |i|
          xs = sets[i]
          next if xs.size <= threshold
          xs.delete(id)
          xs.each { |x| counts[x] -= 1 } if xs.size == threshold
        end
        counts.delete(id)
      end
      hot + limit * (threshold - 1) + sets.sum { |xs| [xs.size - threshold, 0].max }
    end

    def greedy(limit, every)
      known = Set.new
      selected = []
      upper = @inputs.size
      limit.times do
        best = nil
        delta = Set.new
        @choices.each do |id|
          next if known.include?(id)
          gain = expand([id], known, every)
          next unless gain.size > delta.size
          best = id
          delta = gain
        end
        # Any k seeds can add at most k times the largest remaining
        # single-source reach outside an arbitrary covered prefix.
        unless every
          upper = [upper, known.size + limit * ([delta.size, 1].max - 1)].min
          break if delta.size <= 1
        end
        break unless best
        selected << best
        known.merge(delta)
      end
      raise "Replay failed" unless known == expand(selected, Set.new, every)
      raise "Invalid upper" if !every && known.size - selected.size > upper
      [selected, upper]
    end

    def score(seeds, every)
      reached = expand(seeds, Set.new, every)
      followers = reached - seeds
      { decisions: seeds.size, following: followers.size, left: @inputs.size - reached.size,
        by_app: [seeds, followers].map { |xs| xs.map(&:first).tally },
        fan_in: followers.map { @inputs.fetch(_1).size }.tally }
    end

    # Every follower with a direct leaf input requires that leaf as a
    # decision. Split its unit charge among such leaves. No leaf can
    # itself follow. Reserve a full unit for each remaining candidate.
    def every_bound(limit)
      weights = Hash.new(0)
      free = 0
      @inputs.each do |target, deps|
        next if deps.empty? || deps.include?(target)
        leaves = deps.select { @inputs.fetch(_1).empty? }
        if leaves.empty?
          free += 1
        else
          leaves.each { weights[_1] += Rational(1, leaves.size) }
        end
      end
      free + weights.values.max(limit).sum.floor
    end

    def matching_bound(limit, capacity)
      edges = {}
      @inputs.each do |target, deps|
        next if deps.empty? || deps.include?(target)
        leaves = deps.select { @inputs.fetch(_1).empty? }
        edges[target] = leaves.product((0...capacity).to_a)
      end
      count = Cover.new(edges).solve.fetch(:matching).size
      edges.size - count + capacity * limit
    end

    def goal(target)
      # At threshold two the upper bound is a constant plus the budget.
      limit = [target - dual(0, 2), 0].max
      seeds, = greedy(limit, false)
      result = score(seeds, false)
      result.merge(lower: limit, attained: result[:following] >= target)
    end

    def run(limit)
      any, upper = greedy(limit, false)
      upper = [upper, *(1..5).map { dual(limit, _1) }].min
      raise "Invalid dual" if score(any, false)[:following] > upper
      all, = greedy(limit, true)
      bound = [upper, every_bound(limit), matching_bound(limit, 1), matching_bound(limit, 2)].min
      raise "Invalid leaf bound" if score(all, true)[:following] > bound
      { upper: upper, every_upper: bound, any: score(any, false), same: score(any, true), all: score(all, true) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::Panel.load(ARGV).each do |name, graph|
    solver = Chain::Selection.new(graph)
    p [name, solver.run(393), solver.goal(1574)]
  end
end
