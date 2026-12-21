# frozen_string_literal: true

require_relative "../lean/selector_replay"

values = { nil => ".nil_", false => ".false_", true => "(.other 0)", 0 => "(.other 1)",
           "" => "(.string 0)", "ok" => "(.string 1)" }
lines = ["import DecisionConditional",
         "open Sigfactory.DecisionConditional Sigfactory.ControllerRenders Sigfactory.SuperResult",
         "def outcomes (x a b : Value) := let env : Env := fun k => if k == 0 then x else if k == 1 then a else b; " \
         "let l := run wrapper env [.body 0,.body 1]; let r := run wrapper env [.body 0,.body 2]; " \
         "[decide (l ≠ r), decide (l.map Prod.fst ≠ r.map Prod.fst), " \
         "decide (l.map (truthy ∘ Prod.fst) ≠ r.map (truthy ∘ Prod.fst))]"]
counts = [0, 0, 0]
values.keys.repeated_permutation(2) do |a, b|
  parent = Class.new
  child = Class.new(parent) { def keep(x) = x || super }
  obj = child.new
  snapshots = [a, b].map do |value|
    parent.define_method(:keep) { |_x| value }
    target = obj.method(:keep).super_method
    values.keys.map do |x|
      reached = []
      trace = TracePoint.new(:call) do |e|
        reached << target if e.self.equal?(obj) && e.defined_class == parent && e.method_id == :keep
      end
      result = trace.enable { obj.keep(x) }
      [reached, result, !!result]
    end
  end
  values.keys.each_with_index do |x, i|
    diff = snapshots.first[i].zip(snapshots.last[i]).map { |l, r| l != r }
    diff.each_with_index { |changed, j| counts[j] += 1 if changed }
    lines << "#guard outcomes #{values[x]} #{values[a]} #{values[b]} == #{diff}"
  end
end
SelectorReplay.verify(lines)
puts "216 comparisons passed: reached/value/branch #{counts.inspect}"
