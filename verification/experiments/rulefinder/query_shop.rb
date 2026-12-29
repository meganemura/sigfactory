# frozen_string_literal: true

Product = Data.define(:name)
class Stock
  def initialize(items) = @items = items
  def where(name:) = @items.select { |item| item.name == name }
end

tea = Product.new("tea")
stock = Stock.new([tea])
raise unless stock.where(name: "coffee").first.nil?
raise unless stock.where(name: "tea").first == tea
raise unless stock.where(name: "tea").first(1) == [tea]
raise unless stock.where(name: "tea").first(0) == []
raise unless stock.where(name: "coffee").first(1) == []
raise unless Stock.new([String]).where(name: "String").first == String

class OddStock < Stock
  def where(name:)
    result = super
    def result.first(*) = 42
    result
  end
end
raise unless OddStock.new([tea]).where(name: "tea").first(0) == 42
puts "Seven synthetic query probes passed"

[[], [0], [1], [4]].each do |args|
  value = stock.where(name: "coffee").first(*args)
  raise unless [nil, []].include?(value)
end
puts "Four unknown-arity empty-result controls passed"

class ForeignProduct
  def self.name = "tea"
end

both = Stock.new([tea, ForeignProduct]).where(name: "tea")
raise unless both.first == tea && both.last == ForeignProduct
raise unless both.first(1) == [tea] && both.last(1) == [ForeignProduct]
raise unless both.last(0) == [] && both.last(4) == both
raise unless stock.where(name: "coffee").last.nil?
puts "Four last controls passed"

raise unless both[-2] == tea && both[-1] == ForeignProduct
raise unless both[-3].nil? && both[2].nil?
raise unless stock.where(name: "coffee")[0].nil?
raise unless both[0, 1] == [tea]
puts "Signed index and slice controls passed"

raise unless stock.where(name: "tea").fetch(-1, nil) == tea
raise unless stock.where(name: "coffee").fetch(0, false) == false
raise unless [nil].fetch(0, tea).nil? && [false].fetch(0, tea) == false
raise unless both.fetch(-3, tea) == tea
puts "Four fetch controls passed"

raise unless stock.where(name: "tea").fetch(0) { break 42 } == tea
raise unless stock.where(name: "coffee").fetch(0) { break 42 } == 42
raise unless both.fetch(-3) { |i| i } == -3
raise unless [nil].fetch(0) { raise "unexpected fallback" }.nil?
puts "Four block fetch controls passed"

raise unless [tea].fetch(-2) { |j| break 42 if j < 0; tea } == 42
raise unless [tea].fetch(-2) { |j| break 42 if j == -1; tea } == tea
raise unless [tea].fetch(-2) { |j| break 42 if j + 1 == -1; tea } == 42
puts "Three fallback argument controls passed"

matches = stock.where(name: "tea")
raise unless matches.values_at(0, -1, 1, 0) == [tea, tea, nil, tea]
raise unless matches.values_at == []
raise unless stock.where(name: "coffee").values_at(0, -1) == [nil, nil]
raise unless [false, nil].values_at(1, 0, 2) == [nil, false, nil]
puts "Four multiple-index controls passed"

products = [tea, Product.new("coffee")]
pairs = products.flat_map { |p| [p, p.name] }
raise unless pairs.values_at(-4, 2) == products
raise unless pairs.values_at(1, -1) == %w[tea coffee]
raise unless pairs.values_at(0, 4) == [tea, nil]
ragged = products.flat_map { |p| p == tea ? [p] : [p, p.name] }
raise unless ragged.values_at(2) == ["coffee"]
raise unless products.flat_map { break [42] }.values_at(0) == [42]
puts "Five pair projection controls passed"

groups = [[], [tea, "tea", false], []]
raise unless groups.flat_map(&:itself).first == tea
raise unless groups.flat_map(&:itself).last == false
raise unless products.flat_map { [] }.first.nil?
raise unless products.flat_map { [] }.last.nil?
raise unless products.flat_map { break [42] }.first == 42
puts "Five flattened endpoint controls passed"

raise unless [[nil], [tea]].flat_map(&:itself).first.nil?
raise unless [[tea], [nil]].flat_map(&:itself).last.nil?
raise unless [[], [], [false]].flat_map(&:itself).first == false
puts "Three partial endpoint controls passed"

raise unless [nil, tea].filter_map(&:itself).first == tea
raise unless [tea, nil].filter_map(&:itself).last == tea
raise unless [false, 0, nil].filter_map(&:itself) == [0]
raise unless products.filter_map { false }.last.nil?
raise unless products.filter_map { break [false] }.first == false
puts "Five filter_map controls passed"

[true, false].repeated_permutation(2) do |a, b|
  choices = [a ? tea : nil, b ? tea : nil, a ? 42 : tea, b ? 42 : tea]
  raise unless choices.filter_map(&:itself).first == tea
  raise unless choices.reverse.filter_map(&:itself).last == tea
end
puts "Shared branch endpoint controls passed"

def changed_flag(flag, tea, change)
  [0, 1].filter_map do |i|
    if i.zero?
      current = flag
      flag = !flag if change
      current ? tea : nil
    else
      flag ? 42 : tea
    end
  end.first
end

raise unless [true, false].all? { |b| changed_flag(b, tea, false) == tea }
raise unless changed_flag(false, tea, true) == 42
puts "Mutable flag controls passed"

items = [nil, tea, false, 0]
raise unless items.filter_map(&:itself).fetch(-2, false) == tea
raise unless items.filter_map(&:itself).fetch(-3, false) == false
raise unless items.filter_map(&:itself).fetch(1, nil) == 0
raise unless items.filter_map { break [false] }.fetch(0, tea) == false
puts "Four retained fetch controls passed"

[false, true].each do |keep|
  picks = [keep && tea, false, 0].filter_map(&:itself)
  raise unless picks.fetch(-1, nil) == 0
  raise unless picks.fetch(-2, nil) == (keep ? tea : nil)
  raise unless picks.fetch(2, nil).nil?
end
puts "Uncertain fetch bounds passed"

[false, true].each do |flag|
  xs = [flag && tea, !flag && 0].filter_map(&:itself)
  raise unless xs.fetch(-1, :missing) == (flag ? tea : 0)
  raise unless xs.fetch(1, :missing) == :missing
end
puts "Shared flag count controls passed"

[false, true].repeated_permutation(2) do |a, b|
  picked = [a && tea, b && 0, !a && tea, !b && 0].filter_map(&:itself)
  raise unless picked.size == 2
  raise unless picked.fetch(-2) == (a || !b ? tea : 0)
end
puts "Interleaved selection controls passed"

tuples = [false, true].repeated_permutation(3).map do |a, b, c|
  [a && 0, b && 1, !a && 2, c && 3, !b && 4, !c && 5].filter_map(&:itself).values_at(0, 1)
end
raise unless tuples.any? { |x, _| x == 1 } && tuples.any? { |_, y| y == 3 }
raise if tuples.include?([1, 3])
puts "Joint position controls passed"

raise unless [tea, 0].values_at(-1, 1, -3, 0, 2) == [0, 0, nil, tea, nil]
raise unless [].values_at(-1, 0) == [nil, nil]
raise unless [tea].values_at(-2, -1, 0, 0) == [nil, tea, tea, tea]
puts "Signed tuple reconstruction passed"

raise unless [tea, 0].values_at(0, 1, -1) == [tea, 0, 0]
raise unless [tea, 0, false].values_at(0, 1, -1) == [tea, 0, false]
raise unless [tea, 0].values_at(0, -1, 2) == [tea, 0, nil]
raise unless [tea].values_at(0, -1, 2) == [tea, tea, nil]
puts "Variable length controls passed"

raise unless [false, nil].filter_map(&:itself).all?
raise unless [false, 0].filter_map(&:itself).one?
raise if [0, 0].filter_map(&:itself).one?
raise unless [false, nil].filter_map(&:itself).none?
raise if [0].filter_map(&:itself).all? { false }
raise if [tea].filter_map { break [false] }.all?
puts "Predicate controls passed"

[false, true].each do |keep|
  raise if [keep && tea, keep && 0].filter_map(&:itself).one?
  raise unless [keep && tea, !keep && 0].filter_map(&:itself).one?
end
puts "Shared singleton controls passed"
raise if [tea].map { nil }.empty?
raise if [tea].map { false }.all?
raise unless [tea, nil].map { |x| x && 0 }.one?

raise unless [nil].map(&:itself).one?(&:nil?)
raise if [nil].filter_map(&:itself).one?(&:nil?)
traces = %i[map filter_map].map do |producer|
  seen = []
  raise unless [false, tea].public_send(producer, &:itself).any? { |x| seen << x; x }
  seen
end
raise unless traces == [[false, tea], [tea]]
puts "Transfer controls passed"

raise unless [0, tea].one? { |x| break :exit if x == tea; x } == :exit
raise unless [0, "", tea].one? { |x| break :exit if x == tea; x } == false
raise unless [nil, tea].all? { |x| break :exit if x == tea; x } == false
raise unless [false, tea].none? { |x| break nil if x == tea; x }.nil?

results = (0..2).map do |i|
  [0, tea].insert(i, :stop).one? { |v| break :payload if v == :stop; v }
end
raise unless results == [:payload, :payload, false]

raise unless [:a, :b, tea].any? { |x| break x } == :a
raise unless [:b, :a, tea].any? { |x| break x } == :b
raise unless [tea, :b, :a].any? { |x| break x if x != tea; x } == true

coupled = [[:a, tea, :b], [:b, tea, :a]].map do |events|
  events.any? { |x| break x unless x == tea; x }
end
raise unless coupled == [:a, :b]
raise unless [tea, :a, :b].any? { |x| break x unless x == tea; x } == true

varying = [[tea, :a, :b], [nil, false, :a, :b]].map do |events|
  events.any? { |x| break x if [:a, :b].include?(x); x }
end
raise unless varying == [true, :a]

raise unless [false, tea, :stop].any? { |x| break :hit if x == :stop; x } == true
raise unless [false, nil, :stop].any? { |x| break :hit if x == :stop; x } == :hit

raise if [nil, tea].select(&:nil?).empty?
raise if [nil, tea].select(&:nil?).all?
raise unless [nil, tea].select(&:nil?).none?
raise unless [nil, tea].select { |x| x }.one?
raise unless [nil, tea].select { break [0] }.all?

raise unless [nil, tea].reject(&:nil?).all?
raise if [nil, tea].reject { |x| x }.empty?
raise unless [false, tea].reject { nil }.one?
raise unless [false, tea].reject { 0 }.empty?

raise unless [nil].compact.empty? && [nil].compact.all?
raise if [false].compact.empty? || [false].compact.all?
raise unless [nil, false, tea].compact.one?

raise unless [tea, tea].uniq.one?
raise if [0, 0.0].uniq.one?
raise unless [0, 0.0].uniq { :same }.one?
raise unless [false, nil, tea, tea].uniq.one?

raise if [false, tea].uniq { :same }.any?
raise unless [tea, false].uniq { :same }.all?
keys = [0, 0.0].each
raise if [tea, tea].uniq { keys.next }.one?

raise unless [tea, tea].uniq { :shared }.one?
raise if ([tea].uniq { :shared } + [tea].uniq { :shared }).one?

raise if [false].uniq { :a }.one?
raise if [false].uniq { :b }.one?
raise if [false, tea].uniq { :a }.one?
raise unless [false, tea].uniq { |x| x ? :a : :b }.one?

raise unless [tea, nil].uniq { :a }.all?
raise if [tea, nil].uniq { |x| x ? :b : :a }.all?
raise unless [false, tea].uniq { :a }.none?
raise if [false, tea].uniq { |x| x ? :a : :b }.none?

# Both middle chunks already contain a truthy value, but a prefix can hide it.
raise if [false, tea].uniq { :a }.any?
raise unless [false, tea].uniq { |x| x ? :b : :a }.any?
