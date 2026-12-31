# frozen_string_literal: true

class Shop
  Row = Data.define(:method)

  class Other
    attr_reader :writes

    def initialize
      @writes = 0
    end

    def method
      @writes += 1
      :changed
    end
  end

  def run(mode, iteration, size)
    other = Other.new
    rows = Array.new(size) { Row.new(:fruit) }
    original = rows.dup
    case mode
    when :alias
      shared = rows
      shared[-1] = other
    when :override
      rows.define_singleton_method(iteration) { |&block| block.call(other) }
    when :frozen
      rows.freeze
    when :replace_safe
      rows[-1] = Row.new(:apple)
    end

    delivered = []
    used = []
    rows.public_send(iteration) do |row|
      rows[-1] = other if mode == :during && delivered.empty?
      delivered << row
      row = other if mode == :rebind && delivered.size == 1
      used << row
      row.method
    end
    in_snapshot = delivered.all? { |x| original.any? { |v| v.equal?(x) } }
    stable = delivered.zip(used).all? { |x, y| x.equal?(y) }
    [in_snapshot, stable, other.writes, used.size]
  end
end

modes = %i[clean frozen replace_safe alias override during rebind]
iterations = %i[each select reject map filter_map]
counts = Hash.new(0)
modes.product(iterations, (2..6).to_a).each do |mode, iteration, size|
  snapshot, stable, writes, visits = Shop.new.run(mode, iteration, size)
  raise unless visits == (mode == :override ? 1 : size)
  raise unless snapshot == %i[clean frozen rebind].include?(mode)
  raise unless stable == (mode != :rebind)
  raise unless writes == (%i[alias override during rebind].include?(mode) ? 1 : 0)

  counts[[snapshot, stable, writes]] += 1
end
p counts
