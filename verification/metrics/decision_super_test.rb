# frozen_string_literal: true

require_relative "decision_slots"
require_relative "../lean/selector_replay"

root = Class.new { def keep(x) = x + 10 }
parent = Class.new(root) { def keep(x) = x }
child = Class.new(parent) { def keep(x) = super }
receiver = child.new
source = "keep(1)"
site, _, origin, = DecisionSlots.extract(source, :keep).fetch(0)
tokens = {}
forwarders = [child]
baseline = nil
lines = ["import DecisionSuper", "open Sigfactory.DecisionSlots Sigfactory.DecisionSuper"]
snapshots = 0
observe = lambda do |expected, value|
  chain = []
  method = receiver.method(:keep)
  while method
    chain << method
    method = method.super_method
  end
  ids = chain.map { |m| tokens[[m.owner, m.unbind]] ||= tokens.size }
  actual = []
  trace = TracePoint.new(:call) do |event|
    actual << event.defined_class if event.self.equal?(receiver) && event.method_id == :keep
  end
  raise unless trace.enable { receiver.instance_eval(source) } == value
  raise unless actual == chain.take(actual.size).map(&:owner)
  reached = ids.take(actual.size)
  baseline ||= reached
  raise unless ids.first == baseline.first && (baseline == reached) == expected
  forward = chain.zip(ids).filter_map { |m, id| id if forwarders.include?(m.owner) }
  slots = ids.map { |id| "some (.body #{id})" }.join(",")
  lines << "def check#{snapshots} (p : Sigfactory.LookupPair.Path) := " \
           "Sigfactory.DecisionRevision.check [⟨none,#{site},#{origin},false⟩] " \
           "(fun _ => manifest #{source.bytes} [1] (fun n => #{forward}.contains n) p 0) " \
           "[(stamp none #{site} #{origin} false, ⟨#{source.bytes},#{baseline},[1]⟩,0)] [(0,[])]"
  lines << "#guard check#{snapshots} [#{slots}] == #{expected}"
  snapshots += 1
end
observe.call(true, 1)
root.class_eval { def keep(x) = x + 20 }
observe.call(true, 1)
parent.class_eval { def keep(x) = x + 1 }
observe.call(false, 2)
wrapper = Module.new { def keep(x) = super }
forwarders << wrapper
parent.prepend(wrapper)
observe.call(false, 2)
parent.remove_method(:keep)
observe.call(false, 21)
lines << "#guard !check0 [some (.body 0),none,some (.body 1)]"
lines << "#guard !check0 [some (.body 0),some .blocked]"
lines << "#guard check0 [some (.body 0),some (.body 1),none]"
SelectorReplay.verify(lines)
puts "#{snapshots} observed super chains and three partial paths passed"
