# frozen_string_literal: true

# Each definition covers the whole operation, including the subsequent call.
# The receiver starts with an integer. A writer replaces it with a string.
def install(owner, body)
  case body
  when :keep then owner.define_method(:lookup_price) { @price }
  when :write then owner.define_method(:lookup_price) { @price = "pear" }
  end
end

counts = Hash.new(0)
[nil, :keep, :write].repeated_permutation(6) do |plan|
  parent = Class.new
  included = Module.new
  shop = Class.new(parent)
  prepended = Module.new
  other = Class.new
  shop.include(included)
  shop.prepend(prepended)
  instance = shop.new
  owners = [instance.singleton_class, prepended, shop, included, parent, other]
  owners.zip(plan).each { |owner, body| install(owner, body) }
  instance.instance_variable_set(:@price, 7)

  index = plan.take(5).index { |body| body }
  if index
    raise unless instance.method(:lookup_price).owner.equal?(owners.fetch(index))

    instance.lookup_price
    expected = plan.fetch(index) == :keep ? 7 : "pear"
    raise unless instance.instance_variable_get(:@price) == expected

    counts[plan.fetch(index)] += 1
    counts[:unsafe_if_any_keep] += 1 if plan.include?(:keep) && expected == "pear"
    counts[:lost_if_any_write] += 1 if plan.include?(:write) && expected == 7
  else
    raise if instance.respond_to?(:lookup_price)

    counts[:missing] += 1
  end
end
p counts
