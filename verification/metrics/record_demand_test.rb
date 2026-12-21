# frozen_string_literal: true

require_relative "../lean/selector_replay"

cells = { "none" => {}, "(some 0)" => { x: nil }, "(some 1)" => { x: "s" }, "(some 2)" => { x: 2 } }
lines = ["import RecordDemand", "open Sigfactory.RecordMerge Sigfactory.RecordDemand"]
cells.keys.repeated_permutation(3) do |a, b, p|
  patch = cells.fetch(p)
  equal = cells.fetch(a).merge(patch) == cells.fetch(b).merge(patch)
  lines << "example : (choose #{a} #{p} = choose #{b} #{p}) ↔ #{equal ? 'True' : 'False'} := by " \
           "rw [reuse]; decide"
end
raise if { x: 1 }.merge(x: nil) { |_, old, _| old } == { x: nil }

SelectorReplay.verify(lines)
puts "64 cell comparisons and a conflict-block control passed"
