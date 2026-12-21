# frozen_string_literal: true

require_relative "../lean/selector_replay"

def respond_with(mode, error)
  case mode
  when :bare then raise
  when :replace then raise error
  else mode
  end
end

def guarded(right, caught)
  raise caught
rescue ArgumentError
  raise if "x" == right
  :continued
end

lines = ["import DelegateError", "open Sigfactory.DelegateError"]
counts = Hash.new(0)
probes = { false => ".inr false", true => ".inr true", bare: ".inl 0", replace: ".inl 1" }
replies = { nil => ".inr .nil_", false => ".inr .false_", 0 => ".inr (.other 0)",
            "" => ".inr (.string 0)", bare: ".inl 0", replace: ".inl 2" }
[ArgumentError, IOError].product(probes.keys, replies.keys).each do |klass, probe, reply|
  caught = ArgumentError.new
  first = klass.new
  second = klass.new
  entered = false
  right = Object.new
  right.define_singleton_method(:respond_to?) do |name|
    raise "wrong query" unless name == :to_str
    respond_with(probe, first)
  end
  right.define_singleton_method(:==) do |_|
    entered = true
    respond_with(reply, second)
  end
  exit_term = begin
    raise "unexpected result" unless guarded(right, caught) == :continued
    ".inr ()"
  rescue ArgumentError, IOError => e
    id = [caught, first, second].index { |obj| e.equal?(obj) } or raise
    raise "unexpected cause" unless e.cause.equal?(id.zero? ? nil : caught)
    ".inl #{id}"
  end
  counts[exit_term] += 1
  lines << "#guard run 0 (#{probes.fetch(probe)}) (#{replies.fetch(reply)}) == (#{entered}, #{exit_term})"
end
SelectorReplay.verify(lines)
p counts
