# frozen_string_literal: true

# Read generated output only after the four prediction maps have been frozen.
require "json"
require File.expand_path("../transitions", ENV.fetch("CHAIN"))

root, predicted, *traces = ARGV
observed = Hash.new { |h, k| h[k] = [0, 0] }
traces.each do |file|
  JSON.parse(File.read(file)).each do |cell, id, count, bad|
    pair = observed[[cell, id]]
    pair[0] += count
    pair[1] += bad
  end
end
product = inventory(root)
maps = JSON.parse(File.read(predicted))
4.times do |cell|
  puts JSON.generate(%w[m v p].map do |prefix|
    ids = maps.keys.select { _1.start_with?("#{prefix}:") && maps[_1].key?(cell.to_s) }
    status = ids.map { product.dig(_1, 0) || :absent }.tally
    [ids.size, status, ids.count { observed[[cell.to_s, _1]].first.positive? },
     ids.count { observed[[cell.to_s, _1]].last.positive? }]
  end)
end
