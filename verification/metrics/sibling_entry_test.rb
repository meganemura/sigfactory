# frozen_string_literal: true

require_relative "../lean/selector_replay"

def sink(name:, count: (name = nil))
  name
end

lines = ["import SiblingEntry", "open Sigfactory.SiblingEntry"]
[nil, false, true, 1, "x", [], {}].each_with_index do |value, i|
  [sink(name: "s", count: value), sink(count: value, name: "s")].each_with_index do |result, order|
    raise unless result.instance_of?(String)
    pairs = ["(0, some 7)", "(1, none)"]
    pairs.reverse! if order == 1
    lines << "#guard (realize [#{pairs.join(', ')}] (fun _ => #{i})).lookup 0 == some 7"
  end
end
raise unless sink(name: "s").nil?
override = { name: nil }
raise unless sink(name: "s", count: 1, **override).nil?
lines << "#guard select 0 [(0, some 7), (0, none)] != [some 7]"
SelectorReplay.verify(lines)
puts "14 explicit calls and 2 rejection controls"
