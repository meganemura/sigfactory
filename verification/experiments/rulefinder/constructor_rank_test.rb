# frozen_string_literal: true

require_relative "constructor_rank"

g = ConstructorRank.new
parsed = Prism.parse(<<~SHOP)
  class Basket
    def initialize(x, unit:)
      @item = x
      @unit = unit
    end
  end
  class Shop
    def sell
      x = items.sort
      Basket.new(x.first, unit: currency.label)
      Basket.new(items.sort.first, unit: currency.label)
      Basket.new(*args, unit: ignored.label)
      Other.new(ignored.first, unit: ignored.label)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
p1 = [:p, "Basket", "initialize", "x"]
p2 = [:p, "Basket", "initialize", "unit"]
f1 = [:f, "Basket", "@item"]
f2 = [:f, "Basket", "@unit"]
pool = Set[p1, f1, f2]
reached, pairs = g.destinations(pool)
raise unless reached == pool && !reached.include?(p2)
raise unless pairs == { %i[sort first] => Set[p1, f1], %i[items sort] => Set[p1, f1],
                        %i[currency label] => Set[f2] }
