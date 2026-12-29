# frozen_string_literal: true

require_relative "actual_rank"

g = ActualRank.new
g.source_file = "shop.rb"
parsed = Prism.parse(<<~SHOP)
  class Shop
    def sell(x, unit:); end
    def run
      sell(stock.first, unit: currency.name)
      sell(other, unit: code)
      sell(a, unit: b); sell(c, unit: d)
      sell(*items)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
def reason(line)
  ["the value passed at shop.rb:#{line} is untyped, left"]
end
x = [:p, "Shop", "sell", "x"]
raise unless g.align(x, reason(4)) == [:call_node, true, Set[[:stock, :first, :receiver]]]
raise unless g.align([:p, "Shop", "sell", "unit"], reason(4)).last == Set[[:currency, :name, :receiver]]
raise unless g.align(x, reason(5)).last.empty?
raise unless g.align(x, reason(6)).first == :ambiguous
raise unless g.align(x, reason(7)).first == :binding
raise unless g.align(x, reason(8)).first == :no_call
