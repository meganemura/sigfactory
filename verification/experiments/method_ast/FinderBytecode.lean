import EffectiveRoutes

namespace FinderBytecode

structure Body where
  receiver : Nat
  key : Nat
  slot : Nat
  deriving DecidableEq

inductive Op where
  | receiver (id : Nat) | params | symbol (key : Nat) | get | find | dup
  | store (slot : Nat) | leave
  deriving DecidableEq

inductive Value where
  | receiver (id : Nat) | params | symbol (key : Nat) | arg (key : Nat)
  | result (id key : Nat)

def run : List Op → List Value → Option Body
  | .receiver i :: xs, s => run xs (.receiver i :: s)
  | .params :: xs, s => run xs (.params :: s)
  | .symbol k :: xs, s => run xs (.symbol k :: s)
  | .get :: xs, .symbol k :: .params :: s => run xs (.arg k :: s)
  | .find :: xs, .arg k :: .receiver i :: s => run xs (.result i k :: s)
  | .dup :: xs, x :: s => run xs (x :: x :: s)
  | [.store slot, .leave], [.result i k, .result j l] =>
    if i = j ∧ k = l then some ⟨i,k,slot⟩ else none
  | _, _ => none

def emit (b : Body) : List Op :=
  [.receiver b.receiver, .params, .symbol b.key, .get, .find, .dup, .store b.slot, .leave]

theorem decode (b : Body) : run (emit b) [] = some b := by
  simp [emit, run]

theorem agree (source loaded : Body) :
    run (emit loaded) [] = some source ↔ loaded = source := by simp [decode]

#print axioms agree
end FinderBytecode
