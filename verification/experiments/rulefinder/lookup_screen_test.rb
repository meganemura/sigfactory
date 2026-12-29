# frozen_string_literal: true

require_relative "lookup_screen"

g = LookupScreen.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def guarded
      x = params[:item]
      return nil unless x.is_a?(String)
      x
    end
    def wrapped
      params[key].to_s
    end
    def unrelated
      return nil unless Integer === params[:count]
      params[:price]
    end
    def repeated
      return nil unless String === params[:label]
      params["label"]
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
raise unless g.summary(g.slots) == {
  [true, true, true, true] => 2,
  [false, false, false, false] => 1,
  [true, true, false, true] => 1
}
