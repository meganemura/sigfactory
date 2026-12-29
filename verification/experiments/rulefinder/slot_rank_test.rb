# frozen_string_literal: true

require_relative "slot_rank"
g = SlotRank.new
g.visit(Prism.parse(<<~SHOP).value)
  class Shop
    def sell(price)
      params[:unused].to_s
      @label = params[:label]
      sell(params[:price])
      params[:tea].to_s
    end
    def lookup
      if flag
        params[:tea]
      else
        params[:coffee]
      end
    end
  end
SHOP
g.bind
pair = %i[params []]
raise unless g.edges[pair].size == 4 && g.direct[pair].size == 3
raise unless g.direct[%i[[] to_s]] == Set[[:r, "Shop", "sell"]]
product = ProductSlots.new
RBS::Parser.parse_signature(<<~SIG).last.each { product.scan(_1) }
  class Shop
    @label: String
    def sell: (Integer price) -> untyped
    def lookup: () -> bool
  end
SIG
raise unless g.edges[pair] - product.typed == Set[[:r, "Shop", "sell"]]
puts "Shop slot test passed"
