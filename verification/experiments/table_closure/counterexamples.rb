# frozen_string_literal: true

# Each call exercises one failed premise. No examples supply types to measure.rb.
class Shop
  def price = 7
  def quote = price
  def available?(stock) = stock.empty?
  def label(item) = item.to_s
  def quantity(item) = item.size
end

shop = Shop.new
raise unless shop.quote == 7

# An unseen prepend changes dispatch without changing the source of quote.
override = Module.new { def price = "free" }
Shop.prepend(override)
raise unless shop.quote == "free"

# A protocol name alone imposes no return constraint in Ruby.
stock = Object.new
def stock.empty? = nil
raise unless shop.available?(stock).nil?

item = Object.new
def item.to_s = 7
raise unless shop.label(item) == 7

# Even a built-in can have an unknown size.
stream = Enumerator.new { |y| y << 1 }
raise unless shop.quantity(stream).nil?

# The translated body must still be the one that is called.
shop.define_singleton_method(:label) { |_| false }
raise unless shop.label("book") == false
puts "Five premise failures reproduced"
