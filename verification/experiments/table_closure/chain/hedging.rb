# frozen_string_literal: true

require_relative "premise_sweep"

module Chain
  class Hedging
    attr_reader :frontiers, :budget, :ceilings, :blocks

    def initialize(frontiers, budget)
      @frontiers = frontiers
      @budget = budget
      merged = Choices.new
      frontiers.each do |f|
        f.ways.each { |id, paths| merged.ways[id] = (merged.ways.fetch(id, []) + paths).uniq }
      end
      @blocks = merged.components.map do |keys, rows|
        groups = frontiers.map { |f| f.ways.slice(*rows.keys) }
        (0..[keys.size, budget].min).map do |size|
          keys.combination(size).map do |set|
            chosen = set.to_set
            [chosen, groups.each_with_index.map { |part, i| frontiers[i].score(part, chosen) }]
          end.uniq(&:last)
        end
      end
      @ceilings = frontiers.map do |f|
        _, states = f.optimal
        (states[budget] || states.last).last.gain
      end
    end

    def dot(weights, gains)
      weights.each_index.sum { |i| weights[i] * gains[i] }
    end

    # The maximum regret is at least any weighted average of regrets.
    # Compute the smallest such average exactly by budget convolution.
    def oracle(weights)
      raise "Invalid weights" unless weights.size == ceilings.size && weights.all? { _1 >= 0 } && weights.sum.positive?
      dp = [[0, nil]]
      blocks.each do |block|
        options = block.map do |choices|
          choices.map { |keys, gains| [dot(weights, gains), keys] }.max_by(&:first)
        end
        updated = []
        dp.each_with_index do |(prior, link), i|
          options.each_with_index do |(value, keys), j|
            break if i + j > budget
            next if updated[i + j] && updated[i + j].first >= prior + value
            updated[i + j] = [prior + value, [keys, link]]
          end
        end
        dp = updated
      end
      total, link = dp.max_by(&:first)
      selected = Set.new
      while link
        selected.merge(link.first)
        link = link.last
      end
      losses = frontiers.each_with_index.map { |f, i| ceilings[i] - f.score(f.ways, selected) }
      raise "Replay mismatch" unless selected.size <= budget && dot(weights, losses) == dot(weights, ceilings) - total
      [Rational(dot(weights, losses), weights.sum).ceil, losses, selected]
    end

    def refine(losses, selected)
      current = blocks.map do |block|
        scope = block.flatten(1).map(&:first).reduce(Set.new, :|)
        choice = selected & scope
        rows = block.fetch(choice.size)
        rows.find { |keys, _| keys == choice } || raise("Unknown local choice")
      end
      loop do
        best = losses.sort.reverse
        update = nil
        moves = blocks.each_with_index.flat_map do |block, i|
          keys, gains = current[i]
          block.flatten(1).filter_map do |option|
            next if option.first == keys
            delta = losses.each_index.map { |j| gains[j] - option.last[j] }
            [option.first.size - keys.size, i, option, delta]
          end
        end
        bins = moves.group_by(&:first)
        moves.each do |cost, i, option, delta|
          choices = bins.fetch(-cost, [])
          choices = choices + [[0, nil, nil, Array.new(losses.size, 0)]] if cost.zero?
          choices.each do |_, j, other, change|
            next if j && j <= i
            candidate = losses.each_index.map { |n| losses[n] + delta[n] + change[n] }
            rank = candidate.sort.reverse
            next unless (rank <=> best).negative?
            best = rank
            update = [candidate, i, option, j, other]
          end
        end
        break unless update
        losses, i, option, j, other = update
        current[i] = option
        current[j] = other if j
      end
      keys = current.map(&:first).reduce(Set.new, :|)
      raise "Wrong cost" unless keys.size == selected.size
      raise "Wrong losses" unless losses == frontiers.each_with_index.map { |f, i| ceilings[i] - f.score(f.ways, keys) }
      [losses, keys]
    end

    def search(rounds)
      weights = Array.new(frontiers.size, 0)
      weights[0] = 1
      best = nil
      lower = -1
      certificate = nil
      rounds.times do
        bound, losses, keys = oracle(weights)
        if bound > lower
          lower = bound
          certificate = weights.dup
        end
        best = [losses, keys] if !best || losses.max < best.first.max
        break if lower == best.first.max
        weights[losses.index(losses.max)] += 1
      end
      [lower, certificate, *best]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  sweep = Chain::PremiseSweep.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) })
  anchor = sweep.anchor
  names = [:nominal, *sweep.scenarios]
  fs = [sweep.frontier, *sweep.scenarios.map { sweep.frontier([_1]) }]
  h = Chain::Hedging.new(fs, anchor.size)
  lower, weights, losses, keys = h.search(100)
  losses, keys = h.refine(losses, keys)
  raise "Invalid bound" unless h.oracle(weights).first == lower && lower <= losses.max
  p lower: lower, upper: losses.max, overlap: (keys & anchor).size, selected: keys.size
  names.each_with_index do |name, i|
    p scenario: name, weight: weights[i], ceiling: h.ceilings[i],
      original: fs[i].score(fs[i].ways, anchor), hedged: h.ceilings[i] - losses[i]
  end
end
