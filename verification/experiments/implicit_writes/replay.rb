# frozen_string_literal: true

class Shop
  attr_reader :events, :slot, :caught

  def initialize
    @events = []
    @slot = 7
  end

  def first(mode)
    @events << :first
    raise ArgumentError if mode == :before

    @slot = "pear"
    raise ArgumentError if mode == :after
  end

  def second
    @events << :second
    @slot = :second
  end

  def buy(mode, item = first(mode), label: second)
    @events << :body
  rescue ArgumentError
    @events << :rescued
  end

  def test(action)
    @events << action
    raise KeyError if action == :fail

    action == :hit ? ArgumentError : TypeError
  end

  def recover(a, b)
    raise ArgumentError
  rescue test(a), test(b) => @caught
    @events << :handler
  end
end

def error
  yield
  nil
rescue ArgumentError, KeyError => e
  e.class
end

values = [:omitted, nil, false, 7]
entries = Hash.new(0)
values.product(values, %i[before after ok]).each do |a, b, mode|
  shop = Shop.new
  args = a == :omitted ? [] : [a]
  keywords = b == :omitted ? {} : { label: b }
  failure = error { shop.buy(mode, *args, **keywords) }
  stops = a == :omitted && mode != :ok
  expected = []
  expected << :first if a == :omitted
  expected << :second if !stops && b == :omitted
  expected << :body unless stops
  slot = if expected.include?(:second) then :second
         elsif expected.include?(:first) && mode != :before then "pear"
         else 7
         end
  raise unless shop.events == expected && shop.slot == slot && failure == (stops ? ArgumentError : nil)

  entries[[failure, slot]] += 1
end
p entries

matches = Hash.new(0)
%i[hit miss fail].repeated_permutation(2) do |plan|
  shop = Shop.new
  failure = error { shop.recover(*plan) }
  last = plan.index { |a| a != :miss } || 1
  outcome = plan[last]
  expected = plan.take(last + 1)
  expected << :handler if outcome == :hit
  raise unless shop.events == expected && failure == { hit: nil, miss: ArgumentError, fail: KeyError }.fetch(outcome)
  raise unless shop.instance_variable_defined?(:@caught) == (outcome == :hit)
  raise if outcome == :hit && !shop.caught.is_a?(ArgumentError)

  matches[outcome] += 1
end
p matches
