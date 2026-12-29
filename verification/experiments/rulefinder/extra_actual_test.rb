# frozen_string_literal: true

require_relative "extra_actual"

g = ExtraActual.new
g.source_file = "shop.rb"
g.visit(Prism.parse("class Shop; def sell(x); end; end").value)
g.bind
pool = g.slots.dup
raise unless g.supplement("shop.erb", <<~ERB) == :parsed
  <p>店</p><%# sell(fake) %>
  <% items.each do |item| %>
  <%= sell(item.price.to_s) %>
  <% end %>
ERB
raise unless g.supplement("job.rake", "raise 'never run'\nsell(stock.first)") == :parsed
raise unless g.supplement("bad.erb", "<% if x %>") == :syntax
raise unless g.supplement("escaped.erb", "<%%= sell(fake) %>") == :escaped
raise unless pool == g.slots
def check(g, place)
  g.align([:p, "Shop", "sell", "x"], ["the value passed at #{place} is untyped"])
end
raise unless check(g, "shop.erb:1").first == :no_call
raise unless check(g, "shop.erb:3").last == Set[[:price, :to_s, :receiver]]
raise unless check(g, "job.rake:2").last == Set[[:stock, :first, :receiver]]
