# frozen_string_literal: true

class Shop
  def remember
    @held = yield
  end

  def basket(events)
    items = []
    events.each do |event|
      case event
      when :publish then remember { items << 1 }
      when :discard
        items << 1
        nil
      when :number then @held << 2 if @held
      when :symbol then @held << :pear if @held
      when :forget then @held = nil
      end
    end
    items
  end
end

def integers?(events)
  held = false
  events.each do |event|
    case event
    when :publish then held = true
    when :forget then held = false
    when :symbol then return false if held
    end
  end
  true
end

counts = Hash.new(0)
%i[publish discard number symbol forget].repeated_permutation(5) do |events|
  items = Shop.new.basket(events)
  observed = items.all? { |item| Integer === item }
  raise unless integers?(events) == observed

  counts[observed ? :integers : :mixed] += 1
  immediate = events.each_cons(2).any? { |a, b| a == :publish && b == :symbol }
  counts[:missed_by_adjacent_check] += 1 unless immediate || observed
end
p counts

# An observer can retain an append result even when the next block
# discards its result. Assignment syntax for a hash yields the RHS.
raise unless Shop.new.basket(%i[publish discard symbol]) == [1, 1, :pear]

prices = {}
value = (prices[:pear] = 1)
raise unless value == 1 && !value.equal?(prices)

# Discarding the block value never prevents independent aliasing.
items = []
other = items
[1].each { |n| items << n; nil }
other << :pear
raise unless items == [1, :pear]
