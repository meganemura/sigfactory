# frozen_string_literal: true

require "json"

abort "Pass one private summary per target" if ARGV.empty?
keys = %w[same rails sigfactory conflict missing]
counts = keys.to_h { [_1, 0] }
total = sites = 0
ARGV.each do |path|
  data = JSON.parse(File.read(path))
  stats = data.fetch("stats")
  n = stats.fetch("unique")
  rows = data.fetch("counts")
  raise "Unexpected categories" unless (rows.keys - keys).empty? && rows.values.sum == n
  raise "Incomplete replay" unless data.fetch("pairs").values.sum { _1.values.sum } == n

  rows.each { |name, value| counts[name] += value }
  total += n
  sites += stats.fetch("sites")
end
puts JSON.pretty_generate(sites:, unique: total, counts:)
