# frozen_string_literal: true

require_relative "../lean/selector_replay"

class RescueParent
  def run(packet) = packet.last
end

class RescueChild < RescueParent
  attr_reader :first

  def initialize(old, locked)
    @first = 1
    @field = old unless old == :absent
    freeze if locked
  end

  def run(x, lock)
    @field ||= compute(x, lock)
    super([@first, @field, 2])
  end

  def compute(x, lock)
    @first = x
    raise ArgumentError unless lock
    freeze
    3
  end
end

def caller_value(obj, x, lock, handler)
  obj.run(x, lock)
rescue handler
  obj.first
end

values = { nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)" }
handlers = { ArgumentError => "fun b => !b", FrozenError => "fun b => b",
             StandardError => "fun _ => true", KeyError => "fun _ => false" }
lines = ["import SuperRescue", "open Sigfactory.SuperRescue Sigfactory.ControllerRenders",
         "def probe (f : Bool → Bool) (old : Option Value) (locked lock : Bool) (x : Value) := " \
         "caller id f ⟨.other 1, old, locked⟩ (.other 3) (.other 2) x lock"]
count = changed = branches = 0
(values.keys + [:absent]).product([false, true], [false, true], handlers.keys).each do |old, locked, lock, handler|
  field = old == :absent ? "none" : "(some #{values.fetch(old)})"
  rows = values.map do |x, term|
    begin
      result = caller_value(RescueChild.new(old, locked), x, lock, handler)
      expected = "Sum.inr #{values.merge(1 => '(.other 1)', 2 => '(.other 2)').fetch(result)}"
      row = [result, !!result]
    rescue FrozenError, ArgumentError => e
      expected = "Sum.inl #{e.is_a?(FrozenError)}"
      row = [e.class, e.class]
    end
    lines << "#guard probe (#{handlers.fetch(handler)}) #{field} #{locked} #{lock} #{term} == #{expected}"
    row
  end
  rows.combination(2) do |(a, ta), (b, tb)|
    count += 1
    changed += 1 if a != b
    branches += 1 if ta != tb
  end
end
SelectorReplay.verify(lines)
puts "#{count} comparisons, #{changed} value changes, #{branches} branch changes"
