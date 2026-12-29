# frozen_string_literal: true

require_relative "argument_rank"

g = ArgumentRank.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def sell
      discount(price)
      x = price
      format(0, x, unit: currency)
    end
    def update
      @total = tax(price)
      @total = tax(price)
      nil
    end
    def store(label); end
    def run
      store(display(price))
      nil
    end
    def ambiguous
      format(*values, price, unit: currency)
    end
    def setter
      obj.value = price
    end
    def duplicate
      format(unit: currency, unit: price)
    end
    def spread
      format(unit: currency, **opts)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
raise unless g.nested == {
  [:price, :format, 1] => Set[[:r, "Shop", "sell"]],
  [:currency, :format, "unit"] => Set[[:r, "Shop", "sell"]],
  [:price, :tax, 0] => Set[[:f, "Shop", "@total"]],
  [:price, :display, 0] => Set[[:p, "Shop", "store", "label"]]
}
