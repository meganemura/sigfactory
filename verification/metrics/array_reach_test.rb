# frozen_string_literal: true

require_relative "../lean/selector_replay"

class ContinueKey
  def initialize(index, log)
    @index = index
    @log = log
  end

  def ==(_other)
    @log << @index
    false
  end
end

class StopKey < ContinueKey
  def ==(_other)
    @log << @index
    true
  end
end

def attempt(items)
  items.each do |x|
    return 7 if x.is_a?(Integer)
    raise ArgumentError
  rescue ArgumentError
    raise if x == items.last
  end
  8
rescue ArgumentError
  9
end

def run(kinds, flip)
  log = []
  items = kinds.each_with_index.map do |klass, i|
    next 7 if klass == Integer
    obj = klass.new(i, log)
    if i == flip
      obj.define_singleton_method(:==) { |other| !super(other) }
    end
    obj
  end
  result = attempt(items)
  [log, result]
end

lines = ["import ArrayReach", "open Sigfactory.ArrayReach",
         "def ans (hits : List Nat) (i : Nat) := hits.contains i",
         "def expected (hits : List Nat) (i : Nat) : Nat := if ans hits i then 1 else 0",
         "def paths (hits : List Nat) (flip i : Nat) : Sigfactory.ArrayDispatch.Path :=",
         "  [some (.body (if i == flip then 2 else expected hits i))]"]
counts = Hash.new(0)
(0..3).each do |n|
  [Integer, ContinueKey, StopKey].repeated_permutation(n) do |kinds|
    hits = kinds.each_index.select { |i| kinds[i] == StopKey }
    steps = kinds.each_with_index.map { |k, i| k == Integer ? ".inr (.other 7)" : ".inl #{i}" }
    xs = "[#{steps.join(', ')}]"
    log, value = run(kinds, nil)
    exit_term = { 7 => ".returned (.other 7)", 8 => ".exhausted", 9 => ".raised" }.fetch(value)
    lines << "#guard visits (ans #{hits}) #{xs} == #{log}"
    lines << "#guard outcome (ans #{hits}) #{xs} == #{exit_term}"
    kinds.each_index do |i|
      next if kinds[i] == Integer
      changed = run(kinds, i) != [log, value]
      reached = log.include?(i)
      raise if changed && !reached
      counts[[reached, changed]] += 1
      lines << "#guard check (paths #{hits} #{i}) (expected #{hits}) (ans #{hits}) #{xs} == #{!reached}"
    end
  end
end
SelectorReplay.verify(lines)
p counts
