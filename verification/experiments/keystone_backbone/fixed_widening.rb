# frozen_string_literal: true

require_relative "support_families"

module FixedWidening
  module_function

  # Each input can support a proper subset of rows. Track which
  # width-k blocks have acquired a witness in processed columns.
  def distance(rows, n, k)
    full = (1 << rows.size) - 1
    blocks = (1..full).select { _1.digits(2).sum == k }
    cover = (0...full).map do |mask|
      blocks.each_with_index.sum { |b, i| (mask & b) == b ? 1 << i : 0 }
    end
    costs = { 0 => 0 }
    n.times do |h|
      initial = rows.each_with_index.sum { |r, i| r[h] << i }
      next_costs = {}
      cover.each_with_index do |bits, mask|
        next unless (mask & initial) == initial
        price = (mask ^ initial).digits(2).sum
        costs.each do |seen, cost|
          key = seen | bits
          value = cost + price
          next_costs[key] = value if !next_costs.key?(key) || value < next_costs[key]
        end
      end
      costs = next_costs
    end
    costs[(1 << blocks.size) - 1]
  end

  def feasible?(rows, n, k)
    return false unless rows.reduce(:&).zero?
    rows.combination(k + 1).any? do |group|
      (0...n).to_a.permutation(k + 1).any? do |inputs|
        inputs.each_index.all? { |i| group[i][inputs[i]].zero? }
      end
    end
  end

  def measure
    counts = Hash.new(0)
    (0..15).to_a.combination(4) do |rows|
      unless rows.reduce(:&).zero?
        counts[:alternative] += 1
        next
      end
      cost = distance(rows, 4, 2)
      counts[cost] += 1
      next unless cost
      lower = SupportFamilies.distance(rows, 4)
      counts[:strict] += 1 if lower < cost
      counts[:max_gap] = [counts[:max_gap], cost - lower].max
      next unless cost.zero?
      SupportFamilies.widen(rows, 4) do |w|
        counts[w.reduce(:&).zero? ? :kept : :lost] += 1
      end
    end
    counts
  end
end

p FixedWidening.measure if $PROGRAM_NAME == __FILE__
