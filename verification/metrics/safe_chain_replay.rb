# frozen_string_literal: true

require_relative "../lean/selector_replay"

class ChainStep
  def initialize(value, events)
    @value, @events = value, events
  end

  def first
    @events << 1
    raise ArgumentError if @value == :raise
    @value
  end
end

def observe(value, failure, safe)
  events = []
  receiver = value == :absent ? nil : ChainStep.new(value, events)
  arg = lambda do
    events << 2
    raise RangeError if failure
    true
  end
  answer = begin
    safe ? receiver&.first&.equal?(arg.call) : receiver&.first.equal?(arg.call)
  rescue ArgumentError, RangeError
    :raise
  end
  [answer, events]
end

lines = [<<~LEAN]
  import SafeChain
  open Sigfactory.SafeChain Sigfactory.ControllerRenders Sigfactory.FallbackEffects
  def compare (fail : Bool) : Send := fun v s =>
    ⟨if fail then .raises else .returns (if v = .other 1 then .other 1 else .false_), s, [2]⟩
LEAN
terms = {nil => ".returns .nil_", false => ".returns .false_", true => ".returns (.other 1)",
         :raise => ".raises", :absent => ".returns .nil_"}
counts = Hash.new(0)
terms.keys.product([true, false]).each do |value, failure|
  pair = [false, true].map do |safe|
    answer, events = observe(value, failure, safe)
    initial = value == :absent ? ".nil_" : "(.other 2)"
    lines << "#guard decide (step #{safe} (compare #{failure}) " \
      "(step true (fun _ s => ⟨#{terms.fetch(value)}, s, [1]⟩) (direct #{initial} 0)) = " \
      "⟨#{terms.fetch(answer)}, 0, #{events}⟩)"
    [answer, events]
  end
  counts[pair.first == pair.last ? :same : :changed] += 1
end
[nil, false, true].each do |rhs|
  old = nil == rhs
  guarded = nil&.==(rhs)
  raise unless guarded.nil?
  lines << "#guard decide ((step false (nilComparison (fun _ s => direct .nil_ s) #{rhs.nil? ? ".nil_" : rhs ? "(.other 1)" : ".false_"}) " \
    "(direct .nil_ 0)).exit = #{terms.fetch(old)})"
end
SelectorReplay.verify(lines)
puts counts
