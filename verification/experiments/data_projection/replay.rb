# frozen_string_literal: true

module Shop
  Plain = Data.define(:price)
  Reader = Data.define(:price) do
    def price = "pear"
  end
  Converted = Data.define(:price) do
    def initialize(price:)
      super(price: price.to_s)
    end
  end
  Packed = Data.define(:price) do
    def to_h = { price: :pear }
  end
  Child = Class.new(Plain)
  WithModule = Class.new(Plain) do
    prepend Module.new { def to_h = { label: "pear" } }
  end
  Shadow = Data.define(:to_h)
end

def tags(row)
  Hash === row ? row.transform_values(&:class) : :not_a_hash
end

builtin = Data.instance_method(:to_h)
values = [nil, 1, :apple, "pear", false, [1]]
modes = {
  plain: Shop::Plain, inherited: Shop::Child, reader: Shop::Reader,
  converted: Shop::Converted, packed: Shop::Packed, prepended: Shop::WithModule,
  block: Shop::Plain, shadow: Shop::Shadow
}

modes.each do |mode, klass|
  counts = Hash.new(0)
  values.each do |value|
    item = klass.new(value)
    row = mode == :block ? item.to_h { |key, v| [key, v.to_s] } : item.to_h
    expected = tags(row)
    key = klass.members.fetch(0)
    counts[:input_miss] += 1 unless { key => value.class } == expected
    counts[:reader_miss] += 1 unless { key => item.public_send(key).class } == expected

    # In these fixtures Data itself is unchanged. The bound builtin is
    # an observation of storage, not an inference procedure.
    next unless klass.instance_method(:to_h).owner == Data && mode != :block

    slots = builtin.bind_call(item)
    raise unless slots.keys == row.keys && slots.all? { |name, v| v.equal?(row.fetch(name)) }

    counts[:checked] += 1
    raise unless [item].map(&:to_h).map { |r| tags(r) } == [expected]
  end
  standard = %i[plain inherited reader converted].include?(mode)
  raise unless counts[:checked] == (standard ? values.size : 0)
  raise if mode == :reader && counts[:reader_miss].zero?
  raise if mode == :converted && counts[:input_miss].zero?

  p [mode, counts]
end

# The outer hashes are fresh, but mutating a nested value affects both.
item = Shop::Plain.new([1])
first, second = [item, item].map(&:to_h)
raise if first.equal?(second)

first.fetch(:price) << :pear
raise unless second.fetch(:price) == [1, :pear] && item.price.equal?(second.fetch(:price))
