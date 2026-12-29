# frozen_string_literal: true

require_relative "residual"

g = Residual.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def first
      items.sort.join(currency)
    end
    def second
      x = items
      x.sort
    end
    def third
      display(currency)
    end
    def last(price)
      @label = price
      price.round
      price.to_s
    end
  end
SHOP
raise unless parsed.success?
g.visit(parsed.value)
g.bind
pool = g.slots.dup
parts = g.partition(pool)
raise unless pool == g.slots && parts.values.reduce(Set.new, :merge) == pool
%w[first second third].each_with_index do |name, i|
  raise unless parts[i] == Set[[:r, "Shop", name]]
end
raise unless parts[:residual].size == 3
raise unless g.form([:p, "Shop", "last", "price"]) == [:unbound, 2]
raise unless g.form([:f, "Shop", "@label"]) == :local_variable_read_node
raise unless g.form([:r, "Shop", "last"]) == :receiver_call
