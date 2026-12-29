# frozen_string_literal: true

require_relative "core_paths"

module CoreGroups
  module_function

  # Input is a supported matrix. Column and row zero are the true pair.
  def partition(rows)
    slots = (1...rows.first.size).to_h do |j|
      [j, ([1, 2, 4] - [rows[0][j]]).map { |b| (1...rows.size).select { |i| rows[i][j] == b } }]
    end
    raise ArgumentError if slots.values.flatten(1).any?(&:empty?)
    assigned = slots.transform_values { [] }
    (1...rows.size).each do |i|
      j = slots.keys.find { |col| slots[col].include?([i]) }
      return nil unless j
      assigned[j] << i
    end
    groups = assigned.filter_map { |j, owners| [[j], owners.dup] if owners.size == 2 }
    pending = slots.keys.reject { |j| assigned[j].size == 2 }
    parents = lambda do |j|
      slots[j].filter_map { |providers| groups.find { |_, types| (providers - types).empty? } }
    end
    loop do
      j = pending.find { |col| parents.call(col).size + assigned[col].size == 2 }
      break unless j
      merge = parents.call(j).uniq
      groups -= merge
      groups << [[j] + merge.flat_map(&:first), assigned[j] + merge.flat_map(&:last)]
      pending.delete(j)
    end
    blocked = pending.flat_map { |j| parents.call(j) }
    groups - blocked
  end

  def certificate?(rows, groups)
    return false if groups.size < rows.size - rows.first.size
    cols = groups.flat_map(&:first)
    types = groups.flat_map(&:last)
    return false unless cols.uniq == cols && types.uniq == types
    groups.all? do |columns, owners|
      others = rows.each_index.to_a - owners
      columns.all? { |j| others.all? { |i| rows[i][j] == rows[0][j] } } &&
        (rows.first.each_index.to_a - columns).all? { |j| others.reduce(0) { |s, i| s | rows[i][j] } == 7 }
    end
  end
end

module CoreGroups
  # Two groups for each of A and B, one for C. The first column
  # selected in the C group must have exactly two nonbase providers.
  def self.small_rows(rows, groups)
    by_color = groups.group_by { |cols, _| rows[0][cols.first] }
    c, single = by_color.find { |_, list| list.size == 1 }
    anchor = single.first.first.find { |j| rows.count { |row| row[j] != c } == 2 }
    cols = (groups - single).map { |g| g.first.first } + [anchor]
    owners = rows.each_index.select { |i| rows[i][anchor] != c }
    missing = owners.reject { |i| ([0] + cols).any? { |j| rows[i][j] == c } }
    witnesses = missing.map { |i| rows[i].index(c) }.uniq
    common = rows.first.each_index.find { |j| missing.all? { |i| rows[i][j] == c } }
    cols += common ? [common] : witnesses unless missing.empty?
    selected = [0] + owners
    cols.each do |j|
      ([1, 2, 4] - selected.map { |i| rows[i][j] }).each do |b|
        selected << rows.index { |row| row[j] == b }
      end
    end
    selected
  end
end
