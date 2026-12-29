# frozen_string_literal: true

require_relative "argument_paths"

g = ArgumentPaths.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def buy
      @item = stock.find(params[:id])
    end
    def cache
      @saved ||= stock.find(params[:id])
    end
    def other
      @item = nil
    end
    def show
      return nil if flag
      stock.find(params[:id])
    end
    def branch
      @held = stock.find(params[:id]) if flag
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
{
  [:r, "buy"] => :assignment_result, [:f, "@item"] => :multiple,
  [:f, "@saved"] => :conditional_or, [:r, "show"] => :explicit,
  [:f, "@held"] => :nested
}.each do |(kind, name), expected|
  raise unless g.classify([kind, "Shop", name], [:[], :find, 0]) == expected
end
