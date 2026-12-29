# frozen_string_literal: true

require_relative "core_bound"

module CoreDependencies
  module_function

  COLORS = [1, 2, 4].freeze
  WITNESS = %w[
    7111111122 4214444422 1411111122 4124444422 1141111122
    1112141122 1114211122 1111124122 1111112422 4111111222
    1111411112 1111111142 4111111121 4114444424
  ].map { |s| s.chars.map(&:to_i).freeze }.freeze

  def patterns(base, slots, free)
    (slots - free).map do |j, b|
      first = base.dup
      first[j] = b
      choices = [first]
      free.each do |k, x|
        choices += choices.select { |r| r[k] == base[k] }.map { |r| r.dup.tap { |s| s[k] = x } }
      end
      choices.filter_map do |row|
        next if row.uniq.size < 2
        supplies = slots.each_with_index.sum { |(k, x), i| row[k] == x ? 1 << i : 0 }
        fragile = row.each_index.sum { |i| row.count(row[i]) == 1 ? 1 << i : 0 }
        [supplies, fragile]
      end
    end
  end

  # For each deleted input, some requirement elsewhere must lose
  # every provider. Keep all patterns consistent with that choice.
  def possible?(options, todo, all)
    return true if todo.empty?
    choices = todo.map do |j|
      safe = options.reduce(0) do |mask, list|
        mask | list.reduce(all) { |bits, (s, f)| f[j] == 1 ? 0 : bits & s }
      end
      [j, all & ~(safe | (3 << (2 * j)))]
    end
    j, bits = choices.min_by { |_, mask| mask.digits(2).sum }
    until bits.zero?
      bit = bits & -bits
      bits -= bit
      remaining = options.map { |list| list.select { |s, f| s & bit == 0 || f[j] == 1 } }
      next if remaining.any?(&:empty?)
      next unless remaining.reduce(0) { |v, list| list.reduce(v) { |u, (s, _)| u | s } } == all
      return true if possible?(remaining, todo - [j], all)
    end
    false
  end

  def measure(n, deficit)
    counts = Hash.new(0)
    COLORS.repeated_combination(n) do |base|
      sizes = COLORS.map { |b| base.count(b) }
      next unless sizes == sizes.sort.reverse
      slots = base.each_index.flat_map { |j| (COLORS - [base[j]]).map { |b| [j, b] } }
      slots.combination(deficit) do |free|
        flags = Array.new(n, 0)
        free.each { |j, b| flags[j] |= b }
        next if (1...n).any? { |i| base[i] == base[i - 1] && flags[i] < flags[i - 1] }
        counts[:templates] += 1
        options = patterns(base, slots, free)
        next if options.any?(&:empty?)
        counts[:remaining] += 1 if possible?(options, base.each_index.to_a, (1 << slots.size) - 1)
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p CoreBound.minimal?(CoreDependencies::WITNESS)
  (2..4).each { |d| p [d, CoreDependencies.measure(9, d)] }
end
