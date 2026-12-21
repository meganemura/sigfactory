# frozen_string_literal: true

require_relative "selector_replay"

terminal = Module.new { def value = @base }
fallback = Module.new do
  include terminal
  def value = @override || super
end
repeat = Module.new do
  include fallback
  def value = super
end
host = Class.new do
  include repeat
  prepend repeat
end
raise unless host.ancestors.take(7) == [repeat, fallback, terminal, host, repeat, fallback, terminal]
receiver = host.new
frames = []
cursor = receiver.method(:value)
while cursor
  frames << cursor if cursor.owner.equal?(repeat)
  cursor = cursor.super_method
end
raise unless frames.size == 2
lines = ["import OccurrenceResult", "open Sigfactory.SuperResult Sigfactory.OccurrenceAgreement",
  "def bodies : Nat → Body := fun i => if i == 0 then .fallback 0 else .terminal 1",
  "def chain : List Lookup.Slot := [.body 2,.body 0,.body 1,.miss,.body 2,.body 0,.body 1]",
  "#guard continuation (continues bodies) chain 2 [0,4] == some [0,1]"]
tags = {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}
tags.keys.product(tags.keys).each do |a, b|
  receiver.instance_variable_set(:@override, a)
  receiver.instance_variable_set(:@base, b)
  frames.zip([0,4]).each do |frame, i|
    reads = []
    tracer = TracePoint.new(:call) do |e|
      reads << 0 if e.defined_class.equal?(fallback)
      reads << 1 if e.defined_class.equal?(terminal)
    end
    result = tracer.enable { frame.call }
    env = "(fun k => if k == 0 then #{tags.fetch(a)} else #{tags.fetch(b)})"
    lines << "#guard run bodies #{env} (chain.drop #{i+1}) == some (#{tags.fetch(result)},#{reads})"
  end
end
SelectorReplay.verify(lines)
