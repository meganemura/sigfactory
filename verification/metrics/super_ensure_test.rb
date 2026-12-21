# frozen_string_literal: true

require_relative "super_cleanup_fixture"

def caller_value(obj, x, lock, handler)
  obj.run(x, lock)
rescue handler
  obj.first
ensure
  obj.instance_variable_set(:@first, 4)
end

values = { nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)" }
handlers = { ArgumentError => "fun b => !b", FrozenError => "fun b => b",
             StandardError => "fun _ => true", KeyError => "fun _ => false" }
lines = ["import SuperEnsure", "open Sigfactory.SuperRescue Sigfactory.ControllerRenders",
         "def probe (f : Bool → Bool) (old : Option Value) (locked lock : Bool) (x : Value) := " \
         "Sigfactory.SuperEnsure.run f (Sigfactory.SuperEffects.execute ⟨.other 1, old, locked⟩ (.other 3) (.other 2) [.put x, if lock then .freeze else .fail]) (.other 4)"]
count = changed = branches = states = 0
(values.keys + [:absent]).product([false, true], [false, true], handlers.keys).each do |old, locked, lock, handler|
  field = old == :absent ? "none" : "(some #{values.fetch(old)})"
  rows = values.map do |x, term|
    begin
      obj = RescueChild.new(old, locked)
      result = caller_value(obj, x, lock, handler)
      expected = "Sum.inr #{values.merge(1 => '(.other 1)', 2 => '(.other 2)').fetch(result)}"
      row = [result, !!result]
    rescue FrozenError, ArgumentError => e
      expected = "Sum.inl #{e.is_a?(FrozenError)}"
      row = [e.class, e.class]
    end
    first = values.merge(1 => "(.other 1)", 4 => "(.other 4)").fetch(obj.first)
    actual = obj.instance_variable_defined?(:@field) ? "(some #{values.fetch(obj.instance_variable_get(:@field))})" : "none"
    expected = "(⟨#{first}, #{actual}, #{obj.frozen?}⟩, #{expected})"
    lines << "#guard probe (#{handlers.fetch(handler)}) #{field} #{locked} #{lock} #{term} == #{expected}"
    row + [first]
  end
  rows.combination(2) do |(a, ta, fa), (b, tb, fb)|
    count += 1
    states += 1 if fa != fb
    changed += 1 if a != b
    branches += 1 if ta != tb
  end
end
SelectorReplay.verify(lines)
puts "#{count} comparisons, #{changed} value changes, #{branches} branch changes, #{states} first field changes"
