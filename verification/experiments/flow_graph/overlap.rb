# frozen_string_literal: true

# Return-query transitions. Full syntax coverage and a determined tail differ.
require "json"
dir, *names = ARGV
rows = names.map do |name|
  base = File.join(dir, name)
  before, after = [false, true].map { JSON.parse(File.read("#{base}.#{_1}.read")).grep(/^m:/) }
  results = JSON.parse(File.read("#{base}.json")).select { |k, _| k.start_with?("m:") }
  a, b, c, d = 4.times.map { |i| results.select { |_, row| row.key?(i.to_s) }.keys }
  [c - a, a - c, d - b, b - d, (after - before) & d, (after - before) & c, d - after, b & d].map(&:size)
end
puts JSON.generate(rows.transpose.map(&:sum))
