# frozen_string_literal: true

# Keep the Ruby construction independent of the backwards lookup.
class Parcel < Data.define(:items, :flag)
  def initialize(items:, flag: true) = super
end

def surviving(row, history, key)
  history.reverse_each { |patch| return patch.fetch(key) if patch.key?(key) }
  row.fetch(key)
end

def valid?(items, flag)
  Array === items && items.all? { String === _1 } && [true, false, nil].include?(flag)
end

def replay(history, pool)
  initial = { items: pool.first, flag: true }
  parcel = Parcel.new(**initial)
  history.each do |patch|
    previous = parcel
    parcel = previous.with(**patch)
    raise unless parcel.frozen? && parcel.equal?(previous) == patch.empty?
  end

  items = surviving(initial, history, :items)
  flag = surviving(initial, history, :flag)
  raise unless parcel.items.equal?(items) && parcel.flag.equal?(flag)

  before = valid?(parcel.items, parcel.flag)
  changed = 0
  pool.each do |array|
    array << 1
    after = valid?(parcel.items, parcel.flag)
    raise unless after == (before && !items.equal?(array))

    changed += 1 if before != after
    array.pop
  end
  [before, changed]
end

# The two arrays have equal contents but distinct identities.
pool = [["pear"], ["pear"]]
left = [{}] + [*pool, nil, false].map { |v| { items: v } }
right = [{}] + [nil, false, true, 1].map { |v| { flag: v } }
patches = left.product(right).map { |a, b| a.merge(b) }
counts = Hash.new(0)
patches.repeated_permutation(3) do |history|
  valid, changed = replay(history, pool)
  counts[:histories] += 1
  counts[:valid] += 1 if valid
  counts[:invalidated] += changed
end

# A custom initializer can change an omitted field on a nonempty update.
class Reversed < Data.define(:items, :flag)
  def initialize(items:, flag:)
    super(items: items.reverse, flag: flag)
  end
end

source = Reversed.new(items: [1, 2], flag: true)
raise unless source.items == [2, 1] && source.with(flag: false).items == [1, 2]

raise unless counts == { histories: 15_625, valid: 5922, invalidated: 5922 }

p counts
