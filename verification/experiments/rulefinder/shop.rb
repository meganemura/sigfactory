# frozen_string_literal: true

class Shop
  def join = 42
end

class Catalog < Array
  def map = Shop.new
end

class Names < Array
  def join = 42
end

# Holdout witnesses only. Never imported by the learner.
[[], [1], [nil, "tea", 3]].each do |items|
  [items.map(&:to_s), items.select { true }, items.rotate].each do |xs|
    raise unless xs.join.is_a?(String) && xs.length.is_a?(Integer)
  end
end
raise unless Catalog[1].map { _1 }.join == 42
raise unless Names[1].join == 42
raise unless [1].map { break Shop.new }.join == 42
raise unless [].map { break Shop.new }.join == ""
puts "18 ordinary calls, 3 adverse probes and 1 empty control passed"
