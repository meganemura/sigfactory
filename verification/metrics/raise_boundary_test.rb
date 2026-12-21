# frozen_string_literal: true

require_relative "../lean/selector_replay"

def attempt(items)
  items.each do |x|
    raise ArgumentError if x == :fail
    return x
  rescue ArgumentError
    raise if x == items.last
  end
end

lines = ["import RaiseBoundary", "open Sigfactory.RaiseBoundary"]
values = { false => ".false_", nil => ".nil_", 1 => "(.other 1)" }
(0..3).each do |size|
  (values.keys + [:fail]).repeated_permutation(size) do |items|
    terms = items.map { |x| x == :fail ? ".inl #{x == items.last}" : ".inr #{values.fetch(x)}" }
    expected = begin
      value = attempt(items)
      value.equal?(items) ? ".exhausted" : ".returned #{values.fetch(value)}"
    rescue ArgumentError
      ".raised"
    end
    lines << "#guard loop [#{terms.join(', ')}] == #{expected}"
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} each outcomes"
