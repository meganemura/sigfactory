# frozen_string_literal: true

require_relative "selector_replay"

parent = Class.new { def value = @base }
child = Class.new(parent) { def value = @override || super }
child.class_eval do
  def branch = value ? :yes : :no
  def expose = value
end
obj = child.new
tags = {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}
lines = ["import CallerDecision", "open Sigfactory.ExecutedSuper Sigfactory.SuperResult",
  "def bodies : Nat → Body | 0 => .fallback 0 | _ => .terminal 1"]
observe = lambda do |chain|
  tags.keys.product(tags.keys).map do |a,b|
    obj.instance_variable_set(:@override, a)
    obj.instance_variable_set(:@base, b)
    keys = []
    trace = TracePoint.new(:call) do |e|
      keys << (e.defined_class == child ? 0 : 1) if e.method_id == :value
    end
    result = trace.enable { obj.expose }
    env = "(fun k => if k == 0 then #{tags.fetch(a)} else #{tags.fetch(b)})"
    lines << "#guard run bodies #{env} #{chain} == some (#{tags.fetch(result)},#{keys})"
    [[a,b], env, [result,keys], obj.branch]
  end
end
old = observe.call("[.body 0,.body 1]")
child.include(Module.new)
fresh = observe.call("[.body 0,.miss,.body 1]")
counts = Hash.new(0)
old.product(fresh).each do |(xs,a,t,x),(ys,b,u,y)|
  strict = t.last.all? { xs[_1] == ys[_1] }
  counts[[strict,t == u,t.first == u.first,x == y]] += 1
  lines << "#guard Sigfactory.CallerDecision.same " \
    "(Sigfactory.CallerDecision.decision bodies #{a} [.body 0,.body 1]) " \
    "(Sigfactory.CallerDecision.decision bodies #{b} [.body 0,.miss,.body 1]) == #{x == y}"
  lines << "#guard compatible #{a} #{b} #{t.last} == #{t == u}"
end
lines << "#guard !compatible (fun _ => .nil_) (fun _ => .false_) [0,0]"
SelectorReplay.verify(lines)
p counts
