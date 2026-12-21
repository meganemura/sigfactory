# frozen_string_literal: true

require_relative "../lean/selector_replay"

class OrderParent
  def initialize(mask, log)
    log << self
    log << 1 if mask[0] == 1
    freeze if mask[1] == 1
    raise ArgumentError if mask[2] == 1
  end

  def compute(mask, log)
    log << self
    log << 2 if mask[3] == 1
    freeze if mask[4] == 1
    raise RangeError if mask[5] == 1
    true
  end
end

class OrderFirst < OrderParent
  def initialize(mask, log)
    @flag = compute(mask, log)
    super
  end
end

class OrderLast < OrderParent
  def initialize(mask, log)
    super
    @flag = compute(mask, log)
  end
end

def observe(klass, mask)
  log = []
  exit_kind = begin
    klass.new(mask, log)
    :normal
  rescue ArgumentError
    :parentError
  rescue RangeError
    :rhsError
  rescue FrozenError
    :frozenWrite
  end
  row = log.first
  [exit_kind, row.frozen?, row.instance_variable_defined?(:@flag) ? 1 : 0, log.grep(Integer)]
end

lines = [<<~LEAN]
  import WriteOrder
  open Sigfactory.WriteOrder Sigfactory.ControllerRenders
  def action (rhs emit freeze fail : Bool) : Action := fun frozen state =>
    let exit := if fail then Outcome.raises else .returns (.other 1)
    let events := if emit then [if rhs then 2 else 1] else []
    if rhs then assign ⟨exit, state, events⟩ (frozen || freeze) (fun _ _ => 1)
    else parent ⟨exit, state, events⟩ (frozen || freeze)
LEAN
counts = Hash.new(0)
64.times do |mask|
  p, r = [0, 3].map do |offset|
    flags = 3.times.map { |i| mask[offset + i] == 1 }
    "(action #{offset == 3} #{flags.join(" ")})"
  end
  a, b = [[OrderFirst, r, p], [OrderLast, p, r]].map do |klass, first, last|
    obs = observe(klass, mask)
    exit_kind, frozen, state, events = obs
    lines << "#guard decide (thenDo (#{first} false 0) #{last} = ⟨.#{exit_kind}, #{frozen}, #{state}, #{events}⟩)"
    obs
  end
  counts[if a == b then :same
         elsif a.first != b.first then :exit
         elsif a.take(3) != b.take(3) then :state
         else :events_only
         end] += 1
end
SelectorReplay.verify(lines)
puts counts
