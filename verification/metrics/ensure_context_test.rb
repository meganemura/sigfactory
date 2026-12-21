# frozen_string_literal: true

require_relative "../lean/selector_replay"

class ContextReader
  attr_reader :seen

  def initialize(replace)
    @replace = replace
  end

  def close
    @seen = $!&.class
    raise RuntimeError if @replace && $!
    false
  end
end

def protected_body(reader, mode)
  raise ArgumentError unless mode == :normal
  7
rescue ArgumentError
  raise if mode == :escape
  7
ensure
  reader.close
end

def observe(mode, replace)
  reader = ContextReader.new(replace)
  value = begin
    ".inr #{protected_body(reader, mode)}"
  rescue ArgumentError, RuntimeError => e
    ".inl #{e.is_a?(ArgumentError) ? 2 : 3}"
  end
  [reader.seen, value]
end

def with_outer(outer, mode, replace)
  return observe(mode, replace) unless outer
  raise IOError
rescue IOError
  observe(mode, replace)
end

lines = ["import EnsureContext", "open Sigfactory.EnsureContext Sigfactory.ControllerRenders",
         "def cleanup (replace : Bool) (ctx : Option Nat) (_ : Value) (_ : Nat) : Nat × Sum Nat Value :=",
         "  (ctx.getD 0, if replace && ctx.isSome then .inl 3 else .inr .false_)"]
rows = [:normal, :handled, :escape].product([false, true]).map do |mode, replace|
  [false, true].map do |outer|
    seen, value = with_outer(outer, mode, replace)
    ctx = outer ? "(some 1)" : "none"
    exit_term = mode == :escape ? ".inl 2" : ".inr 7"
    state = { nil => 0, IOError => 1, ArgumentError => 2 }.fetch(seen)
    lines << "#guard run false (.other 1) 0 #{ctx} (#{exit_term} : Sum Nat Nat) (cleanup #{replace}) == (#{state}, #{value})"
    [seen, value]
  end
end
SelectorReplay.verify(lines)
puts "#{rows.count { |a, b| a != b }}/6 outer edits visible, #{rows.count { |a, b| a.last != b.last }} exit changes"
