# frozen_string_literal: true

require_relative "review_rank"

g = Residual.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def order
      ignored.discard
      @item = item.price
      flag ? goods.sort : goods.sort
    end
    def sell
      display(price)
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
counts = source_counts(g, g.slots)
raise unless counts.select { |_, n| n.positive? } == {
  [:goods, :sort, :receiver] => 1, [:price, :display, 0] => 1
}
node = Prism.parse("items.map { show(value: price) }").value
hit = node.breadth_first_search { |n| n.is_a?(Prism::CallNode) && n.name == :price }
path = ancestry(node, hit)
raise unless path.include?(:block_node) && path.include?(:keyword_hash_node)

wide = WideScreen.new
wide.visit(parsed.value)
raise unless wide.wide(wide.slots)[[:ignored, :discard, :receiver]] == 1
