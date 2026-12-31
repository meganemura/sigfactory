# frozen_string_literal: true

require_relative "shape"
require_relative "notation"

def observe(value)
  case value
  when Array then value.map { |v| observe(v) }
  when Hash then value.transform_values { |v| observe(v) }
  else value.class
  end
end

def fixture(body)
  scope = Module.new
  scope.module_eval("class Shop; def pack(x, y) = #{body}\nend")
  scope.const_get(:Shop).new
end

def compare(body, inputs, counts)
  model = Shape.new(body)
  shop = fixture(body)
  inputs.each do |x, y|
    tags = { x: x.class, y: y.class }
    actual = observe(shop.pack(x, y))
    [[:tags, {}], [:keys, { x: x, y: y }]].each do |policy, keys|
      predicted = model.predict(tags, keys)
      if predicted.nil?
        counts[[policy, :unknown]] += 1
      else
        raise body unless predicted == actual
        raise body if Hash === actual && actual.keys != predicted.keys

        Notation.check(predicted) if policy == :tags
        counts[[policy, :matched]] += 1
      end
    end
  end
end

bodies = [
  "[x, y]", "[y, x]", "[x, x]", "[x, y]",
  "{ x => 1, y => 2 }", "{ x => 1, x => 2 }",
  "{ fruit: x }", "{ price: x }",
  "{ fruit: x, price: y }", "{ fruit: y, price: x }"
]
counts = Hash.new(0)
values = [1, "pear", :fruit, nil]
bodies.each { |body| compare(body, values.permutation(2), counts) }
p counts

# Include equal values and distinct values of the same class.
counts = Hash.new(0)
values = [1, 2, "pear", "apple", :fruit, :price, nil]
inputs = values.product(values)
["{ x => 1, y => :last }", "{ x => y, fruit: 1, y => x }",
 "[[x, y], { fruit: x }]", "{ price: [y, x] }"].each do |body|
  compare(body, inputs, counts)
end
p counts

controls = ["[x, *y]", "{ **x }", "[x.call]", "{ x.to_s => y }", "[x = y]"]
controls.each { |body| raise if Shape.new(body).predict({ x: Integer, y: String }) }
puts "#{controls.size} unsupported controls"

# The same tags permit both one key and two. A call-specific record
# cannot be exported as a general signature for these inputs.
model = Shape.new("{ x => 1, y => :last }")
tags = { x: Symbol, y: Symbol }
raise unless model.predict(tags).nil?
same = model.predict(tags, { x: :fruit, y: :fruit })
distinct = model.predict(tags, { x: :fruit, y: :price })
raise unless same == { fruit: Symbol } && distinct == { fruit: Integer, price: Symbol }
puts "same input tags, different records"

# A return-time observation does not constrain later writes by aliases.
row = fixture("[x, y]").pack(1, :fruit)
snapshot = observe(row)
shared = row
shared[0] = "pear"
raise unless snapshot == [Integer, Symbol] && observe(row) == [String, Symbol]
puts "alias changed an element"

# A summary for a call must cover every occurrence, including state changes.
body = "[x.fruit, x.fruit]"
model = Shape.new(body)
raise unless model.predict({ x: Object }).nil?
prediction = model.predict({ [:x, :fruit] => String })
steady = Object.new
def steady.fruit = "pear"
changing = Object.new
def changing.fruit
  @called ? 1 : (@called = true; "pear")
end
shop = fixture(body)
raise unless observe(shop.pack(steady, nil)) == prediction
raise unless observe(shop.pack(changing, nil)) == [String, Integer]
raise if prediction == [String, Integer]
puts "a first-call tag fails on a later call"
