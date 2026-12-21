# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import HandlerMembership", "open Sigfactory.HandlerMembership"]
modes = %i[public protected private]
counts = Hash.new(0)
modes.product([true, false], [nil, *modes]).each do |initial, copy, edit|
  base = Class.new do
    def method_missing(name, *) = 3
    send(initial, :method_missing)
  end
  child = Class.new(base)
  child.define_method(:method_missing, base.instance_method(:method_missing)) if copy
  child.send(edit, :method_missing) if edit
  obj = child.new
  raise unless obj.public_send(:sf_probe) == 3
  actual = child.instance_methods(false).include?(:method_missing)
  counts[actual] += 1
  entry = if copy
    "(.definition #{edit != :private} 4)"
  elsif edit && edit != initial
    "(.visibility #{edit != :private})"
  else
    ".absent"
  end
  lines << "#guard listed #{entry} == #{actual}"
end
SelectorReplay.verify(lines)
p counts
