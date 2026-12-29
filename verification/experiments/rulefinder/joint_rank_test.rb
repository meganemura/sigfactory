# frozen_string_literal: true

require_relative "joint_rank"

g = ExtraActual.new
g.source_file = "shop.rb"
g.visit(Prism.parse("class Shop; def sell(x); end; end").value)
g.bind
g.supplement("shop.erb", "<%= sell(items.sort.first.to_s) %>")
rank = JointRank.new
id = [:p, "Shop", "sell", "x"]
2.times { rank.actual(g, "a", id, ["the value passed at shop.erb:1 is untyped"]) }
rank.add("a", [:r, "Shop", "sell"], [[:first, :to_s, :receiver]], :result)
rank.add("b", [:r, "Shop", "sell"], [[:first, :to_s, :receiver]], :result)
raise unless rank.counts == {
  [:first, :to_s, :receiver] => {actual_root: 1, result: 2},
  [:sort, :first, :receiver] => {actual_nested: 1},
  [:items, :sort, :receiver] => {template_uncertain: 1}
}
