# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import HandlerMembership", "import HandlerPath",
         "open Sigfactory.HandlerMembership Sigfactory.HandlerPath"]
counts = Hash.new(0)
modes = [nil, :public, :protected, :private]
modes.product(modes, [false, true], [false, true]).each do |local, outer, forwards, early|
  next if !outer && forwards
  parent = Class.new { def method_missing(*) = [3] }
  host = Class.new(parent)
  mod = Module.new
  if outer
    if forwards
      mod.module_eval { def method_missing(*) = [1, *super] }
    else
      mod.module_eval { def method_missing(*) = [1] }
    end
    mod.send(outer, :method_missing)
  end
  host.prepend(mod) if early
  if local
    host.class_eval { def method_missing(*) = [2] }
    host.send(local, :method_missing)
  end
  host.prepend(mod) unless early
  index = host.ancestors.index(host)
  raise unless index == 1
  visible = host.instance_methods(false).include?(:method_missing)
  trace = host.new.public_send(:sf_probe)
  counts[[visible, trace.first == 1]] += 1
  project = lambda do |mode, id|
    mode ? "(.definition #{mode != :private} #{id})" : ".absent"
  end
  a = project.call(outer, 1)
  b = project.call(local, 2)
  lines << "#guard atOrigin [some #{a}, some #{b}] (some #{index}) == some #{visible}"
  lines << "#guard trace (fun i => i == 1 && #{forwards}) [erase #{a}, erase #{b}, .body 3] == #{trace}"
end
SelectorReplay.verify(lines)
p counts
