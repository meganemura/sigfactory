# frozen_string_literal: true

require_relative "query_space"

first = QuerySpace::WORLDS
last = QuerySpace::CASES.map { QuerySpace.describe(_1, :last) }
raise unless first.uniq.sort_by(&:inspect) == last.uniq.sort_by(&:inspect)
reference = QuerySpace.infer(first.uniq)
# Replay the unique minimum derived by minimum.rb, omitting empty zero-limit rows.
minimum = first.uniq.reject { |bits, _| !bits[1] && bits[3] }
raise unless minimum.size == 12 && QuerySpace.infer(minimum) == reference
options = minimum.map do |row|
  first.each_index.select { |i| first[i] == row }.group_by { |i| last[i] }
end
counts = Hash.new(0)
weights = Hash.new(0)
repairs = Hash.new(0)
options.first.keys.product(*options.drop(1).map(&:keys)).each do |sample|
  result = QuerySpace.infer(sample.uniq)
  errors = result.count do |cube, tags|
    last.uniq.any? { |w, t| QuerySpace.matches?(cube, w) && !tags.include?(t) }
  end
  key = [result == reference, errors]
  counts[key] += 1
  weights[key] += options.zip(sample).map { |group, row| group.fetch(row).size }.reduce(:*)
  missing = minimum - sample
  raise unless QuerySpace.infer((sample + missing).uniq) == reference
  repairs[missing.size] += 1
end
p changed: first.zip(last).count { |a, b| a != b }, counts: counts, weights: weights, repairs: repairs
canonical = options.map { _1.keys.first }
p canonical: QuerySpace.infer(canonical.uniq) == reference, missing: minimum - canonical
