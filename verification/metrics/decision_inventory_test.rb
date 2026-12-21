# frozen_string_literal: true

require_relative "decision_inventory"
require_relative "../lean/selector_replay"

source = 'def run(flag); "日"; keep(1); keep(Integer("bad", exception: flag)); keep(Integer("1")); end'
sites = DecisionInventory.sites(source, :keep)
offsets = source.b.enum_for(:scan, /keep/).map { Regexp.last_match.begin(0) }
raise unless sites == offsets.zip([false, true, false])
rows = offsets.flat_map { |i| [2 * i] }
rows.insert(2, rows[1] + 1)
lines = ["import DecisionInventory", "open Sigfactory.DecisionInventory",
         "def sites : List Site := [#{sites.map { |i, flag| "(#{i},#{flag})" }.join(',')}]",
         "def accept (rows seeds : List Nat) := audit sites rows (fun p => [p]) (seeds.map fun p => (p, []))",
         "#guard accept #{rows} #{rows}"]
rows.each do |id|
  lines << "#guard !accept #{rows - [id]} #{rows}"
  lines << "#guard !accept #{rows} #{rows - [id]}"
end
lines << "#guard !accept #{rows.reverse} #{rows}"
lines << "#guard !accept #{rows + rows} #{rows}"
["keep(a)", "keep(value: 1)", "keep(*args)", "other.keep(1)", "keep(1) { 2 }",
 "keep(Integer('1', **opts))", "keep("].each do |bad|
  raise bad if DecisionInventory.sites("keep(1); #{bad}", :keep)
end
SelectorReplay.verify(lines)
puts "3 sites, 4 alternatives, 10 rejected mutations and 7 unsupported inputs passed"
