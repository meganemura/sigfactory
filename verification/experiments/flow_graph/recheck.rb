# frozen_string_literal: true

# Recheck recorded counterexamples against a new spelling of the same slots.
# No value from a trace may enter the solver. Successful observations are
# not stored individually, so a changed prediction with any old matches
# needs a fresh observation instead of a replay.
require "json"
before, after, trace = ARGV.map { JSON.parse(File.read(_1)) }
raise "Changed keys" unless before.transform_values(&:keys) == after.transform_values(&:keys)
puts JSON.generate(trace.map do |cell, id, count, bad, examples|
  old = before.fetch(id).fetch(cell)
  current = after.fetch(id).fetch(cell)
  next [cell, id, count, bad] if old == current
  raise "Repeat observation" unless count == bad && examples && !examples.empty?
  outcomes = examples.map { |tags| (tags & current).empty? }.uniq
  raise "Repeat observation" unless outcomes.size == 1
  [cell, id, count, outcomes.first ? count : 0]
end)
