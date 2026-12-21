# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = [<<~LEAN]
  import PredicateSuper
  open Sigfactory.PredicateSuper Sigfactory.SuperResult
  def bodies : Nat → Body
    | 0 => .delegate
    | 1 => .fallback 0
    | 2 => .terminal 1
    | _ => .terminal 2
LEAN

counts = Hash.new(0)
{nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}.each do |value, term|
  [true, false].each do |parent_flag|
    parent = Class.new { define_method(:flag) { parent_flag } }
    layer = Module.new
    child = Class.new(parent) do
      include layer
      def flag = @override || super
    end
    wrapper = Module.new do
      def flag = super
    end
    child.prepend(wrapper)
    row = child.new
    row.instance_variable_set(:@override, value)
    raise unless child.ancestors.take(4) == [wrapper, child, layer, parent]
    target = row.method(:flag)
    observe = lambda do |last|
      owners = []
      trace = TracePoint.new(:call) do |event|
        owners << event.defined_class if row.equal?(event.self) && event.callee_id == :flag
      end
      result = trace.enable { row.flag }
      raise unless owners == (value ? [wrapper, child] : [wrapper, child, last])
      result
    end
    old = observe.call(parent)
    layer.define_method(:flag) { !parent_flag }
    actual = observe.call(layer)
    raise unless row.method(:flag).owner == target.owner
    same = (old ? true : false) == (actual ? true : false)
    counts[same ? :skipped : :changed] += 1
    flags = parent_flag ? ["(.other 1)", ".false_"] : [".false_", "(.other 1)"]
    env = "(fun i => if i == 0 then #{term} else if i == 1 then #{flags.first} else #{flags.last})"
    [[old, [2,3,0,4], [0,2,1,4,6,3]], [actual, [2,3,5,4], [0,2,1,4,5]]].each do |answer, slots, path|
      reads = value ? [0,2,1] : path
      lines << "#guard Sigfactory.PredicateReads.run (store (fun k => #{slots}[k]?) #{env}) " \
        "(program bodies [0,1,2,3]) == some (#{answer ? true : false}, #{reads})"
    end
    raise unless same == (value ? true : false)
  end
end
SelectorReplay.verify(lines)
puts counts
