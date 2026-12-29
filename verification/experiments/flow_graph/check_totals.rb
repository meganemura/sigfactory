# frozen_string_literal: true

# Sum product statuses and independently observed slots from four compare runs.
require "json"
raise "Expected one comparison per app" unless ARGV.size == 4
apps = ARGV.map do |file|
  rows = File.readlines(file).map { JSON.parse(_1) }
  raise "Incomplete comparison" unless rows.size == 4 && rows.all? { _1.size == 3 }
  rows
end
apps.transpose.each do |group|
  puts JSON.generate(group.transpose.map do |slots|
    totals = Hash.new(0)
    slots.each do |n, status, observed, refuted|
      raise "Unaccounted slot" unless status.values.sum == n && refuted <= observed && observed <= n
      totals["determined"] += n
      totals["observed"] += observed
      totals["refuted"] += refuted
      status.each { |key, count| totals[key] += count }
    end
    totals
  end)
end
