# frozen_string_literal: true

require_relative "parameter_pairs"

g = ParameterPairs.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def buy(x, y, unit:)
      x.discard
      y = other if flag
      @cost = y.price
      @unit = unit.label
      x.total
    end
    def shadow(x)
      items.each { |x| @cost = x.price }
    end
    def run
      buy(item, thing, unit: currency)
      buy(*items, unrelated, unit: currency)
      shadow(item)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
x = [:p, "Shop", "buy", "x"]
raise unless g.pairs(x, live: false).size == 2
raise unless g.pairs(x) == [[:item, :total, 0]]
raise unless g.pairs([:p, "Shop", "buy", "unit"]) == [[:currency, :label, "unit"]]
raise unless g.pairs([:p, "Shop", "buy", "y"]).empty?
raise unless g.pairs([:p, "Shop", "shadow", "x"]).empty?
