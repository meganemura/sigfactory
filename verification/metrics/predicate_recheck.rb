# frozen_string_literal: true

# In-memory controls, never run against application models.
require "active_record"
require "sqlite3"
require_relative "boolean_query_dispatch"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.boolean :flag }
class Sample < ActiveRecord::Base
end

probe = BooleanQueryDispatch
lines = [<<~LEAN]
  import PredicateReads
  open Sigfactory.PredicateReads
  -- A zero version denotes the original method. A changed method has
  -- no modeled semantics. The final key holds the nullable input.
  def sample : List Nat → Program
    | [] => .read 6 fun cell =>
      match cell with
      | 0 => .result (Sigfactory.BooleanQuery.query none)
      | 1 => .result (Sigfactory.BooleanQuery.query (some false))
      | 2 => .result (Sigfactory.BooleanQuery.query (some true))
      | _ => .stop
    | key :: rest => .read key fun version => if version == 0 then sample rest else .stop
  def adaptive : Program := .read 0 fun k => .read k fun v => .result (v == 1)
  #guard run (fun i => [2,0,1][i]?) adaptive == some (true, [0,2])
  #guard run (fun i => [1,0,1][i]?) adaptive == some (false, [0,1])
  #guard run (fun i => [2,0][i]?) adaptive == none
  open Sigfactory.PredicateRecheck
  def deps : Inventory := fun i => if i == 0 then some [] else some [0,1,2,3,4,5,6]
  #guard replay (fun _ => some true) (.leaf 1) deps (fun _ => none) == none
  #guard replay (fun _ => some true) (.leaf 1) (fun _ => none) (fun _ => some true) == none
  #guard replay (fun _ => some true) (.gate false (.leaf 0) (.leaf 1)) deps (fun _ => none) == some (true, [0])
LEAN
counts = Hash.new(0)
[nil, false, true].product(probe::PATH + %i[cell unrelated]).each do |cell, edit|
  row = Sample.create!(flag: cell).reload
  old = row.flag?
  trace = probe.trace(row)
  raise unless trace == probe::PATH
  path = trace.map { |name| probe::PATH.index(name) }
  codes = {nil => 0, false => 1, true => 2}
  start = [0] * path.length << codes.fetch(cell)
  before = probe.snapshot(row)
  if edit == :cell
    row.flag = !cell
  else
    row.define_singleton_method(edit) { |*, **| true }
  end
  after = probe.snapshot(row)
  checks = before.zip(after).map { |a, b| a == b } << (cell == row[:flag])
  finish = checks.take(path.length).map { |equal| equal ? 0 : 1 } << codes.fetch(row[:flag])
  raise unless checks.all? == (edit == :unrelated)
  [true, false].product([true, false]).each do |gate, left|
    touched = []
    right = -> { touched << 1; row.flag? }
    actual = gate ? (left && right.call) : (left || right.call)
    keep = touched.empty? || edit == :unrelated
    if keep
      raise unless actual == (touched.empty? ? left : old)
      counts[touched.empty? ? :skipped : :retained] += 1
    else
      counts[:unknown] += 1
    end
    program = "(fun i => if i == 0 then Program.result #{left} else sample #{path})"
    s = "(fun k => #{start}[k]?)"
    t = "(fun k => #{finish}[k]?)"
    lines << "#guard run #{s} (sample #{path}) == some (#{old}, #{path + [6]})"
    result = keep ? "some (#{actual}, #{[0] + touched})" : "none"
    lines << "#guard replay (decisions #{s} #{program}) (.gate #{gate} (.leaf 0) (.leaf 1)) " \
      "(required #{s} #{program}) (check #{s} #{t}) == #{result}"
    lines << "#guard replay (fun i => some (if i == 0 then #{left} else #{old})) " \
      "(.gate #{gate} (.leaf 0) (.leaf 1)) (audit deps deps) (fun k => #{checks}[k]?) == #{result}"
  end
end
# Deliberately omit the getter from an otherwise complete fixture list.
# A green replay under this inventory must not be used as a certificate.
row = Sample.create!(flag: false).reload
old = row.flag?
before = probe.snapshot(row)
row.define_singleton_method(:flag) { true }
changed = row.flag?
checks = before.zip(probe.snapshot(row)).map { |a, b| a == b } << (row[:flag] == false)
raise unless !old && changed && checks.each_index.reject { |i| checks[i] } == [3]
lines << "def observed : Checks := fun k => #{checks}[k]?"
lines << "#guard replay (fun _ => some #{old}) (.leaf 1) deps observed == none"
lines << "#guard replay (fun _ => some #{old}) (.leaf 1) (fun _ => some [0,1,2,4,5,6]) observed == some (false, [1])"
lines << "#guard Sigfactory.PredicateTree.decideTree (fun _ => some #{changed}) (.leaf 1) == some (true, [1])"
lines << "#guard replay (fun _ => some #{old}) (.leaf 1) (audit deps (fun _ => some [0,1,2,4,5,6])) observed == none"
lines << "#guard replay (fun _ => some #{old}) (.leaf 1) (audit deps (fun _ => some [0,1,2,4,5,6])) (fun _ => some true) == none"
SelectorReplay.verify(lines)
puts counts
