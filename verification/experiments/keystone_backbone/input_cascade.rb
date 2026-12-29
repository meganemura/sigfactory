# frozen_string_literal: true

module InputCascade
  module_function

  # Each bit denotes support for the pair omitting that table.
  # 7 is a true solution, 0 rejects at least two tables.
  SINGLE = [1, 2, 4].freeze
  COLUMNS = (SINGLE + [7]).product(SINGLE, SINGLE).freeze

  def outcome(cols)
    valid = cols.select { |c| c.first == 7 }
    possible = cols.select { |c| c.first == 7 || c.reduce(:|) == 7 }
    if possible.size > valid.size && [1, 2].all? { |i| possible.reduce(0) { |s, c| s | c[i] } == 7 }
      return :feedback
    end
    return :direct if [1, 2].any? { |i| valid.reduce(0) { |s, c| s | c[i] } == 7 }
    :fixed
  end

  def families
    COLUMNS.repeated_combination(4) do |cols|
      next unless cols.any? { |c| c.first == 7 }
      weight = 24 / cols.tally.values.map { |n| [1, 1, 2, 6, 24][n] }.reduce(:*)
      yield cols, weight * 3
    end
  end

  def edits(cols)
    cols.each_with_index do |col, j|
      col.each_with_index do |value, i|
        next if value == 7
        edited = cols.map(&:dup)
        edited[j][i] = 0
        yield edited
      end
    end
  end

  def measure
    counts = Hash.new(0)
    families do |cols, weight|
      result = outcome(cols)
      counts[result] += weight
      next if result == :fixed
      valid = cols.count { |c| c.first == 7 }
      counts[:lost] += weight * 8
      counts[:kept] += weight * (4 - valid)
      next unless result == :feedback
      edits(cols) { |edited| counts[[:edit, outcome(edited)]] += weight * 2 }
    end
    counts
  end
end

p InputCascade.measure if $PROGRAM_NAME == __FILE__
