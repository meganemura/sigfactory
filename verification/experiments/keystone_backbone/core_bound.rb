# frozen_string_literal: true

module CoreBound
  module_function

  COLORS = [1, 2, 4].freeze

  def build(base)
    rows = [[7] + base]
    base.each_with_index do |color, j|
      (COLORS - [color]).each do |replacement|
        row = base.dup
        row[j] = replacement
        missing = COLORS - row
        rows << [missing.first || replacement] + row
      end
    end
    rows
  end

  def survivors(rows)
    types = rows.dup
    inputs = rows.first.each_index.to_a
    loop do
      before = [types.size, inputs.size]
      types.select! { |row| inputs.reduce(0) { |bits, j| bits | row[j] } == 7 }
      inputs.select! { |j| types.reduce(0) { |bits, row| bits | row[j] } == 7 }
      return types.size - 1 if before == [types.size, inputs.size]
    end
  end

  def minimal?(rows)
    survivors(rows) == rows.size - 1 &&
      (1...rows.size).all? { |i| survivors(rows.take(i) + rows.drop(i + 1)).zero? }
  end

  def measure(n)
    counts = Hash.new(0)
    COLORS.repeated_permutation(n) do |base|
      rows = build(base)
      unless survivors(rows).positive?
        counts[:forward] += 1
        next
      end
      counts[:extra] += 1
      counts[:minimal] += 1 if minimal?(rows)
      counts[:lost] += 2 * n * (n + 1)
      counts[:kept] += n
    end
    counts
  end
end

(2..7).each { |n| p [n, CoreBound.measure(n)] } if $PROGRAM_NAME == __FILE__
