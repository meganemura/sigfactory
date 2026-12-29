# frozen_string_literal: true

require_relative "field_pairs"

g = FieldPairs.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def sell(x, unit:)
      @item.before
      @item = x
      @item.discard
      @unit = unit
      @cost = @unit.price
      @item.total
    end
    def change(x)
      x = other if flag
      @changed = x
      @changed.price
    end
    def run
      sell(product, unit: currency)
      change(product)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
raise unless g.evidence([:f, "Shop", "@item"]).last == [[:product, :total, 0]]
raise unless g.evidence([:f, "Shop", "@unit"]).last == [[:currency, :price, "unit"]]
raise unless g.evidence([:f, "Shop", "@changed"]).first == :unlinked

c = FieldPairs.new
c.visit(Prism.parse(<<~SHOP).value)
  class Basket
    def initialize(x, unit:)
      @item = x
      @unit = unit
      @cost = @item.total
      @label = @unit.label
    end
  end
  Basket.new(product, unit: currency)
  Other.new(unknown, unit: other)
SHOP
c.bind
inputs = c.constructor_sources
raise unless c.evidence([:f, "Basket", "@item"]).last.empty?
raise unless c.evidence([:f, "Basket", "@item"], inputs).last == [[:product, :total, 0]]
raise unless c.evidence([:f, "Basket", "@unit"], inputs).last == [[:currency, :label, "unit"]]
