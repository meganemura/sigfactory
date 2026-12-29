# frozen_string_literal: true

require_relative "write_rank"

sites = WriteSites.new
sites.index("shop.rb", "@item = stock.first\n@item = choose(stock, stock)\n@item = price\n")
def reason(line, value)
  "the value written at shop.rb:#{line} is untyped (first unknown: `#{value}`), so sigfactory leaves it untyped"
end
raise unless sites.locate("@item", [reason(1, "stock")]) == [:adjacent, Set[[:stock, :first, :receiver]]]
raise unless sites.locate("@item", [reason(2, "stock")]).first == :ambiguous
raise unless sites.locate("@item", [reason(3, "price")]).first == :isolated
raise unless sites.locate("@other", [reason(1, "stock")]).first == :write
g = SpanScreen.new
g.visit(Prism.parse("class Shop; def label; link_to { title + tag.span }; end; end").value)
raise unless g.paths(g.slots) == { [[false, true, :+]] => 1 }
