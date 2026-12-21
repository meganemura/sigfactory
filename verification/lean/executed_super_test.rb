# frozen_string_literal: true

require_relative "selector_replay"

base = Class.new { def value = @base }
host = Class.new(base) { def value = @override || super }
mod = Module.new { def value = @alternate }
obj = host.new
tags = {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}
lines = ["import ExecutedSuper", "open Sigfactory.ExecutedSuper Sigfactory.SuperResult SuperLookup",
  "def bodies : Nat → Body | 0 => .fallback 0 | i => .terminal i",
  "def oldChain : List Lookup.Slot := [.body 0,.body 1]",
  "def newChain : List Lookup.Slot := [.body 0,.body 2,.body 1]",
  "#guard path (continues bodies) oldChain != path (continues bodies) newChain"]
samples = tags.keys.repeated_permutation(3).to_a
observe = lambda do |chain|
  samples.map do |a,b,c|
    obj.instance_variable_set(:@override,a)
    obj.instance_variable_set(:@base,b)
    obj.instance_variable_set(:@alternate,c)
    ids = []
    trace = TracePoint.new(:call) do |e|
      ids << [host,base,mod].index(e.defined_class) if e.method_id == :value
    end
    result = trace.enable { obj.value }
    env = "(fun k => if k == 0 then #{tags.fetch(a)} else if k == 1 then #{tags.fetch(b)} else #{tags.fetch(c)})"
    lines << "#guard path (calls bodies #{env}) #{chain} == some #{ids}"
    lines << "#guard run bodies #{env} #{chain} == some (#{tags.fetch(result)}, #{ids})"
    [ids, result]
  end
end
before = observe.call("oldChain")
host.include(mod)
after = observe.call("newChain")
SelectorReplay.verify(lines)
p before.zip(after).map { |(x,a),(y,b)| [x == y, a == b] }.tally
