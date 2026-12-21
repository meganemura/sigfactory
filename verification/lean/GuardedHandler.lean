import HandlerPath
namespace Sigfactory.GuardedHandler
open Lookup HandlerPath

structure Guard where
  selector : String
  arity : Nat

inductive Rule where
  | terminal
  | guarded (g : Guard)

def handles (rule : Rule) (name : String) (argc : Nat) :=
  match rule with
  | .terminal => true
  | .guarded g => g.selector == name && g.arity == argc

def calls (guards : Nat → Rule) (name : String) (argc id : Nat) :=
  !handles (guards id) name argc

-- The same input reaches every delegating handler unchanged.
theorem split (guards : Nat → Rule) (name argc) (ids : List Nat) (xs ys : List Slot) :
    let c := calls guards name argc
    trace c (ids.map Slot.body ++ xs) = trace c (ids.map Slot.body ++ ys) ↔
      (∃ i ∈ ids, handles (guards i) name argc = true) ∨ trace c xs = trace c ys := by
  dsimp only
  induction ids with
  | nil => simp
  | cons i ids ih =>
    have eq : calls guards name argc i = !handles (guards i) name argc := rfl
    cases h : handles (guards i) name argc <;> simp [trace, eq, h, ih]

theorem changed (guards : Nat → Rule) (name argc) (ids : List Nat)
    (a b : Nat) (xs ys : List Slot) (different : a ≠ b) :
    let c := calls guards name argc
    trace c (ids.map Slot.body ++ .body a :: xs) ≠
      trace c (ids.map Slot.body ++ .body b :: ys) ↔
      ∀ i ∈ ids, handles (guards i) name argc = false := by
  dsimp only
  have e := split guards name argc ids (.body a :: xs) (.body b :: ys)
  dsimp only at e
  rw [Ne, e]
  simp [trace, different]

#print axioms changed
end Sigfactory.GuardedHandler
