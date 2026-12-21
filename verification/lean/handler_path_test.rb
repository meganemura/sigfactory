# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import HandlerPath", "open Sigfactory.HandlerPath"]
counts = Hash.new(0)
[false, true].product(%i[empty terminal delegate]).each do |forward, kind|
  base = Class.new do
    private def method_missing(name, log)
      log << 3
    end
  end
  host = Class.new(base)
  if forward
    host.class_eval { private def method_missing(name, log) = (log << 1; super) }
  else
    host.class_eval { private def method_missing(name, log) = log << 1 }
  end
  receiver = host.new
  before = receiver.method(:method_missing).unbind
  old = receiver.public_send(:probe, [])
  mod = Module.new
  case kind
  when :terminal
    mod.module_eval { private def method_missing(name, log) = log << 2 }
  when :delegate
    mod.module_eval { private def method_missing(name, log) = (log << 2; super) }
  end
  host.include(mod)
  raise unless before == receiver.method(:method_missing).unbind
  new_log = receiver.public_send(:probe, [])
  counts[old == new_log] += 1
  calls = "(fun i => (i == 1 && #{forward}) || (i == 2 && #{kind == :delegate}))"
  middle = kind == :empty ? ".miss" : ".body 2"
  lines << "#guard trace #{calls} [.body 1, .body 3] == #{old}"
  lines << "#guard trace #{calls} [.body 1, #{middle}, .body 3] == #{new_log}"
  lines << "#guard decide (spine #{calls} [.inl (.body 1), .inr 3] = " \
    "spine #{calls} [.inl (.body 1), .inl (#{middle}), .inr 3]) == #{old == new_log}"
end
SelectorReplay.verify(lines)
p counts
