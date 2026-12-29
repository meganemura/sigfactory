# frozen_string_literal: true

require_relative "reserved_order"
require_relative "proof_reuse"

module Chain
  class ProtectedHull < ReservedOrder
    def self.vertices(curve)
      hull = []
      curve.each_with_index do |s, k|
        next if k.positive? && s.gain == curve[k - 1].gain
        while hull.size >= 2
          i, j = hull.last(2)
          break if (curve[j].gain - curve[i].gain) * (k - j) > (s.gain - curve[j].gain) * (j - i)
          hull.pop
        end
        hull << k
      end
      hull
    end

    def hull_order(rows)
      solver = Residual.new(rows)
      parts = solver.components.flat_map.with_index do |(_, local), index|
        sub = Residual.new(local)
        states = sub.ranges
        ProtectedHull.vertices(states).each_cons(2).map do |i, j|
          before = sub.selected(states[i])
          after = sub.selected(states[j])
          raise "Non-nested vertices" unless before.subset?(after) && after.size == j
          slope = Rational(states[j].gain - states[i].gain, j - i)
          [slope, index, after - before, local]
        end
      end
      order = []
      endpoints = []
      parts.sort_by { |slope, index, batch, _| [-slope, batch.size, index] }.each do |_, _, batch, local|
        picked = order.to_set
        until batch.empty?
          key = batch.max_by { score(local, picked | [_1]) }
          order << key
          picked << key
          batch.delete(key)
        end
        endpoints << order.size
      end
      [order, endpoints]
    end

    def report(shared)
      budget = population / 10
      target = (population * 2).ceildiv(5)
      allowed = components.flat_map(&:first).to_set - protected_targets
      rows = ProofReuse.restrict(ways, allowed)
      exact = Residual.new(ways).ranges.map(&:gain)
      limited = Residual.new(rows).ranges.map(&:gain)
      sequence, endpoints = hull_order(rows)
      picks = Set.new
      gains = [0] + sequence.map { |key| score(ways, picks.add(key)) }
      raise "Invalid picks" unless picks.subset?(allowed) && picks.size == sequence.size
      raise "Missed vertex" unless endpoints.all? { |k| gains[k] == limited[k] }
      raise "Lost saturation" unless gains.last == exact.last && gains.last == limited.last
      p shared: shared, endpoints: endpoints.size
      [exact, limited, gains].each do |curve|
        p budget: curve[budget], threshold: curve.index { _1 >= target }, saturation: curve.index(curve.last)
      end
      [exact, limited].each do |curve|
        gap = gains.each_index.map { |k| (curve[k] || curve.last) - gains[k] }
        raise "Exceeded optimum" if gap.min.negative?
        worst = gap.index(gap.max)
        p worst: gap.max, first: worst, misses: gap.count(&:positive?)
        [worst, budget, gains.index { _1 >= target }, sequence.size].uniq.each do |k|
          check(sequence.take(k).to_set, gains[k])
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::ProtectedHull.new(runs, shared).report(shared) }
end
