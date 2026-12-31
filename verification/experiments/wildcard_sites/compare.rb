# frozen_string_literal: true

# Bit i represents a report at site i. A nonempty set triggers the
# expanded scan, even if it contains just one report.
def scan(initial, expanded, sites)
  sites | (sites.zero? ? initial : expanded)
end

checks = 0
(0...16).to_a.repeated_permutation(3) do |initial, expanded, prior|
  first = scan(initial, expanded, prior)
  second = scan(initial, expanded, first)
  third = scan(initial, expanded, second)
  raise unless first.zero? == second.zero? && second == third
  checks += 1
end

# Each method installs the selector used in the next one. The execution
# order stays fixed while the positions of the three call sites vary.
def exercise(names, order)
  scope = Module.new
  handler = Class.new
  basket = Class.new { def label = "pear" }
  scope.const_set(:Handler, handler)
  scope.const_set(:Basket, basket)
  handler.define_singleton_method(names.first) { |_key| :define_singleton_method }
  bodies = names.each_with_index.map do |name, index|
    arguments = case index
                when 0 then "Handler, :#{names[1]}, proc { |_key| :define_singleton_method }"
                when 1 then "Handler, :#{names[2]}, proc { |_key| :define_method }"
                when 2 then "Basket, :label, proc { 1 }"
                end
    "def self.step#{index}; #{name}(:log).to_proc.call(#{arguments}); end"
  end
  scope.module_eval("class Handler\n#{bodies.values_at(*order).join("\n")}\nend")
  fruit = basket.new
  raise unless fruit.label == "pear"
  3.times { |i| handler.public_send("step#{i}") }
  raise unless fruit.label == 1
end

changes = 0
cases = 0
[:method, :public_method, :singleton_method].permutation.each do |names|
  [0, 1, 2].permutation.each do |order|
    exercise(names, order)
    # Model inputs are stipulated, independent of the Ruby execution.
    first = scan(1 << order.index(0), 0b111, 0)
    second = scan(1 << order.index(0), 0b111, first)
    raise unless second == 0b111
    changes += 1 if (first & -first) != (second & -second)
    cases += 1
  end
end
p checks: checks, executions: cases, earliest_site_changes: changes
