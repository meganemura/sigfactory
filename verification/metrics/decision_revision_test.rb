# frozen_string_literal: true

require_relative "decision_slots"
require_relative "../lean/selector_replay"

before = 'keep(Integer("1", exception: false))'
after = before.sub('"1"', '"x"')
row = DecisionSlots.extract(before, :keep).fetch(0)
raise unless DecisionSlots.extract(after, :keep) == [row]
site, slot, source, nullable = row
raise unless slot.nil? && nullable

# Only execute these fixed synthetic snippets.
obj = Object.new
def obj.keep(x) = x
original = obj.method(:Integer)
raise unless obj.instance_eval(before) == 1 && obj.instance_eval(after).nil?
def obj.Integer(*, **) = nil
raise unless obj.method(:Integer) != original && obj.instance_eval(before).nil?

lines = ["import DecisionRevision", "open Sigfactory.DecisionSlots Sigfactory.DecisionRevision",
         "def rows : List Row := [⟨none,#{site},#{source},true⟩]",
         "def tag (b : Bool) := stamp none #{site} #{source} b",
         "def old : Context := ⟨#{before.bytes},[1],[1]⟩",
         "def tickets : List Ticket := [(tag false, old, 0), (tag true, old, 1)]",
         "def replayWith (ctx : Context) (node : Nat) (seed : Bool) := " \
         "check rows (fun o => some (ctx, if o == tag false then 0 else node)) tickets " \
         "([(0, []), (1, [2]), (2, [1])] ++ if seed then [(2, [])] else [])"]
[before, after].product([1, 2], [1, 2], [1, 0], [true, false]).each do |text, impl, claim, node, seed|
  same = text == before && impl == 1 && claim == 1 && node == 1 && seed
  lines << "#guard replayWith ⟨#{text.bytes},[#{impl}],[#{claim}]⟩ #{node} #{seed} == #{same}"
end
lines << "#guard !check rows (fun _ => none) tickets [(0, []), (1, [])]"
SelectorReplay.verify(lines)
puts "32 revision combinations, missing manifest and two Ruby changes passed"
