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

class Restocked < Array
  def map(&block)
    self << :tea
    super(&block)
  end
end

stock = Restocked.new
raise unless stock.empty?
raise unless stock.map { break Shop.new }.join == 42
raise unless [].select { break Shop.new }.length.zero?
puts "Restock counterexample and empty select passed"

class AlteredCount < Array
  def length = "many"
end

# Exercise the same call site through normal and escaped paths.
def receipt(stock, replacement)
  stock.map { |item| break replacement if item.nil?; item }.join
end

raise unless receipt(["tea"], Names["coffee"]) == "tea"
raise unless receipt([nil], ["coffee"]) == "coffee"
raise unless receipt([nil], Names["coffee"]) == 42
raise unless [1].select { break [2] }.length == 1
raise unless [1].select { break AlteredCount[2] }.length == "many"
puts "Five exit-specific dispatch probes passed"

class SkipsBlock < Array
  def map = Names["ignored"]
end

def forced_receipt(stock)
  stock.map { break ["tea"] }.join
end

raise unless forced_receipt([1]) == "tea"
raise unless forced_receipt([]) == ""
raise unless forced_receipt(SkipsBlock[1]) == 42
puts "Forced exit, empty and skipped block probes passed"
