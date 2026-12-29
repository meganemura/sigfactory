# frozen_string_literal: true

# Read a single cohort. Enforce paired inputs before reducing to totals.
require "json"
rows = ARGF.map { JSON.parse(_1) }.group_by(&:first)
raise "Empty cohort" if rows.empty?
rows.each_value do |four|
  raise "Unpaired rows" unless four.map { _1[1, 2] } == [false, true].product([false, true])
  four.map(&:last).first.each_key do |kind|
    cells = four.map { _1.last.fetch(kind) }
    raise "Denominator changed" unless cells.map(&:first).uniq.one?
    raise "Library changed syntax" unless cells.each_slice(2).all? { |a, b| a[1] == b[1] }
    cells.each { |n, _, typed, causes| raise unless n == typed + causes.values.sum }
  end
end
4.times do |cell|
  reasons = Hash.new(0)
  totals = %w[result field param].map do |kind|
    rows.values.map do |group|
      n, read, typed, why = group[cell].last.fetch(kind)
      why.each { |k, v| reasons[k] += v }
      [n, read, typed]
    end.transpose.map(&:sum)
  end
  puts JSON.generate([cell, totals, reasons.sort_by { |k, v| [-v, k] }.partition { !_1.first.include?("+") }])
end
