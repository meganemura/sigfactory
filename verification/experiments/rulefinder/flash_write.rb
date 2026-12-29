# frozen_string_literal: true

class ShopFlash
  attr_reader :stored
  def initialize(reply)
    @reply = reply
  end

  def []=(key, value)
    @stored = [key, value]
    @reply
  end
end

def rows(values)
  values.product(values, [true, false], [:notice, "notice"]).map do |rhs, ret, assignment, key|
    flash = ShopFlash.new(ret)
    out = assignment ? (flash[key] = rhs) : flash.[]=(key, rhs)
    raise unless flash.stored.last.equal?(rhs)
    [assignment, [flash, key, rhs, ret, nil], out]
  end
end

train = rows([nil, false, 0, :tea])
held = rows([nil, false, [], {}, "coffee", Object.new])
grammar = (0..4).to_a.repeated_permutation(2).to_a
def learn(rows, grammar)
  grammar.select do |lhs, rhs|
    rows.all? { |flag, slots, out| slots[flag ? lhs : rhs].equal?(out) }
  end
end
weak = learn(train.select { |_, slots, _| slots[2].equal?(slots[3]) }, grammar)
fits = learn(train, grammar)
raise unless fits.one? && learn(held, fits) == fits
warn "equal=#{weak.size} train=#{train.size} fits=#{fits} held=#{held.size} errors_if_setter=#{held.count { |_, s, y| !s[3].equal?(y) }}"

# Transfer any type predicate from the learned operand. The model separately
# supplies the stack effect of a normal call and the saved operand for writes.
a, b = fits.first.map { %w[receiver key value returned nilValue].fetch(_1) }
puts <<~LEAN
  def sendStep {V : Type} (returned : V) (stack : List V) : List V :=
    returned :: stack
  def finish {V : Type} (assign : Bool) (value returned : V) (stack : List V) :=
    let saved := if assign then value :: stack else stack
    let after := sendStep returned saved
    if assign then after.tail else after

  theorem writeType {V : Type} (assign : Bool) (value returned : V)
      (stack : List V) (P : V → Prop) :
      (∃ v, finish assign value returned stack = v :: stack ∧ P v) ↔
      P (if assign then #{a} else #{b}) := by
    cases assign <;> simp [finish, sendStep]
  #print axioms writeType
LEAN
