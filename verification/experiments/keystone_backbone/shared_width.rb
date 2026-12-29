# frozen_string_literal: true

module SharedWidth
  module_function

  # Each table has two bit sets of inputs, one per type.
  def propagate(tables, width, full)
    blocks = tables.combination(width).map do |group|
      group.transpose.map { _1.reduce(:&) }
    end
    inputs = full
    types = 3
    loop do
      old = [types, inputs]
      blocks.each do |a, b|
        a &= inputs
        b &= inputs
        types &= 2 if a.zero?
        types &= 1 if b.zero?
        inputs &= (types.odd? ? a : 0) | (types >= 2 ? b : 0)
      end
      return old if old == [types, inputs]
    end
  end

  def measure(size, width)
    full = (1 << size) - 1
    counts = Hash.new(0)
    (0..full).to_a.repeated_permutation(6) do |values|
      tables = values.each_slice(2).to_a
      a, b = tables.transpose.map { _1.reduce(:&) }
      exact = (a.zero? ? 0 : 1) | (b.zero? ? 0 : 2)
      local, inputs = propagate(tables, width, full)
      raise unless (local & exact) == exact && (inputs & (a | b)) == (a | b)
      raise if width >= 2 && inputs != (a | b)
      if exact.zero?
        counts[:empty] += 1
        counts[:masked] += 1 unless local.zero?
      elsif exact == 3
        counts[:alternative] += 1
      elsif local == exact
        counts[:forward] += 1
      else
        counts[:extra] += 1
        excluded = tables.map { _1[exact == 1 ? 1 : 0] }
        size.times do |h|
          missing = excluded.count { _1[h].zero? }
          counts[missing == 1 ? :lost : :kept] += missing
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  [2, 3].product([1, 2]).each { |n, k| p [n, k, SharedWidth.measure(n, k)] }
end
