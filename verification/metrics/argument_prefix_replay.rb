# frozen_string_literal: true

require_relative "../lean/selector_replay"

class ArgumentProbe
  def initialize(mask)
    @mask = mask
    @events = []
  end

  def step(index)
    @events << index
    raise ArgumentError if @mask[index] == 1
    index
  end

  def receiver
    step(0)
    self
  end

  def combine(*args)
    raise "argument order" unless args == [1, 2, 3, 4]
    step(5)
  end

  def observe
    freeze if @mask[6] == 1
    status = begin
      @result = receiver.combine(step(1), step(2), step(3), step(4))
      :normal
    rescue ArgumentError
      :rhsError
    rescue FrozenError
      :frozenWrite
    end
    [status, frozen?, @result || 0, @events]
  end
end

lines = [<<~LEAN]
  import ArgumentPrefix
  open Sigfactory.ArgumentPrefix Sigfactory.WriteOrder
  def step (mask i : Nat) : Action := fun f s =>
    ⟨if mask.testBit i then .rhsError else .normal, f, s, [i]⟩
  def storeResult : Action := fun f _ =>
    assign (Sigfactory.FallbackEffects.direct (.other 5) 0) f (fun _ _ => 5)
  def sample (mask : Nat) :=
    execute (step mask 0 (mask.testBit 6) 0) (([1,2,3,4,5].map (step mask)) ++ [storeResult])
LEAN
counts = Hash.new(0)
128.times do |mask|
  exit_kind, frozen, state, events = ArgumentProbe.new(mask).observe
  lines << "#guard decide (sample #{mask} = ⟨.#{exit_kind}, #{frozen}, #{state}, #{events}⟩)"
  counts[exit_kind == :rhsError ? events.last : exit_kind] += 1
end
SelectorReplay.verify(lines)
puts counts
