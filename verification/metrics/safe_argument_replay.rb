# frozen_string_literal: true

require_relative "../lean/selector_replay"

class GuardedAssignment
  def initialize(value, mask)
    @value, @mask, @events = value, mask, []
    freeze if mask[2] == 1
  end

  def receiver
    @events << 0
    raise RangeError if @mask[0] == 1
    @value
  end

  def argument
    @events << 1
    raise ArgumentError if @mask[1] == 1
    true
  end

  def observe(safe)
    trace = TracePoint.new(:c_call) { |t| @events << 2 if t.callee_id == :equal? }
    kind = begin
      trace.enable do
        if safe
          @field = receiver&.equal?(argument)
        else
          @field = receiver.equal?(argument)
        end
      end
      :normal
    rescue RangeError, ArgumentError
      :rhsError
    rescue FrozenError
      :frozenWrite
    end
    state = instance_variable_defined?(:@field) ? {nil => 1, false => 2, true => 3}.fetch(@field) : 0
    [kind, frozen?, state, @events]
  end
end

lines = [<<~LEAN]
  import SafeArgument
  open Sigfactory.SafeArgument Sigfactory.ArgumentPrefix Sigfactory.WriteOrder
  def step (m i : Nat) : Action := fun f s =>
    ⟨if i < 2 && m.testBit i then .rhsError else .normal, f, s, [i]⟩
  def start (m : Nat) := step m 0 (m.testBit 2) 0
  def tailSteps (m v : Nat) : List Action :=
    [step m 1, step m 2, fun f s => assign (Sigfactory.FallbackEffects.direct (.other v) s) f (fun _ _ => v)]
LEAN
counts = Hash.new(0)
{nil => ".nil_", false => ".false_", true => "(.other 1)", 0 => "(.other 0)"}.each do |value, term|
  8.times do |mask|
    result = [true, false].map do |safe|
      kind, frozen, state, events = GuardedAssignment.new(value, mask).observe(safe)
      send = "(tailSteps #{mask} #{value.equal?(true) ? 3 : 2})"
      expr = safe ? "guarded (start #{mask}) #{term} #{send} (storeNil (fun _ => 1))" : "execute (start #{mask}) #{send}"
      lines << "#guard decide (#{expr} = ⟨.#{kind}, #{frozen}, #{state}, #{events}⟩)"
      [kind, frozen, state, events]
    end
    counts[result.first == result.last ? :same : :changed] += 1
  end
end
SelectorReplay.verify(lines)
puts counts
