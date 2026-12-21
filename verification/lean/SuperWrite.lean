import FallbackEffects
namespace Sigfactory.SuperWrite
open ControllerRenders FallbackEffects

-- A total silent write, with a fixed RHS. The parent may read or
-- modify the state, emit events or raise.
def first (write : Nat → Nat) (parent : Nat → Obs) (s : Nat) :=
  parent (write s)

def last (write : Nat → Nat) (rhs : Value) (p : Obs) : Obs :=
  match p.exit with
  | .raises => p
  | .returns _ => ⟨.returns rhs, write p.state, p.events⟩

-- Normal Class#new ignores initialize's return. Track the state on
-- failure as well, since the partially initialized object may escape.
def constructor (p : Obs) : Obs :=
  match p.exit with
  | .raises => p
  | .returns _ => { p with exit := .returns (.other 0) }

theorem newExact (write : Nat → Nat) (rhs : Value) (parent : Nat → Obs) (s) :
    constructor (first write parent s) = constructor (last write rhs (parent s)) ↔
      (parent (write s)).events = (parent s).events ∧
      match (parent s).exit with
      | .raises => (parent (write s)).exit = .raises ∧
          (parent (write s)).state = (parent s).state
      | .returns _ => (∃ v, (parent (write s)).exit = .returns v) ∧
          (parent (write s)).state = write (parent s).state := by
  unfold first
  generalize parent (write s) = a
  generalize parent s = b
  obtain ⟨e, x, es⟩ := a
  obtain ⟨f, y, fs⟩ := b
  cases e <;> cases f <;> simp [constructor, last, and_comm]

theorem separate (write : Nat → Nat) (rhs : Value) (parent : Nat → Obs) (s v)
    (ok : (parent s : Obs).exit = .returns v)
    (same : constructor (first write parent s) = constructor (last write rhs (parent s))) :
    first write parent s = last write rhs (parent s) ↔
      (parent (write s)).exit = .returns rhs := by
  rw [newExact, ok] at same
  simp only [last, ok, first]
  obtain ⟨events, _, state⟩ := same
  cases h : parent (write s) with
  | mk e x es => simp [h] at events state; simp [events, state]

#print axioms newExact
#print axioms separate
end Sigfactory.SuperWrite
