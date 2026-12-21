import RaiseFactory
namespace Sigfactory.RescueOrder

-- Output tokens encode the selected observation, not source positions.
structure Clause where
  accepts : Nat → Bool
  output : Nat

def first (kind : Nat) : List Clause → Option Nat
  | [] => none
  | c :: cs => if c.accepts kind then some c.output else first kind cs

theorem append (k : Nat) (pre rest : List Clause) :
    first k (pre ++ rest) = (first k pre).orElse (fun _ => first k rest) := by
  induction pre with
  | nil => rfl
  | cons c cs ih => cases h : c.accepts k <;> simp [first, h, ih]

theorem swap (k : Nat) (pre rest : List Clause) (a b : Clause) :
    first k (pre ++ a :: b :: rest) ≠ first k (pre ++ b :: a :: rest) ↔
    first k pre = none ∧ a.accepts k = true ∧ b.accepts k = true ∧ a.output ≠ b.output := by
  rw [append, append]
  cases h : first k pre <;> cases ha : a.accepts k <;> cases hb : b.accepts k <;>
    simp [first, ha, hb]

theorem message (cs : List Clause) (reads : Nat → Bool) (k x y : Nat) :
    RaiseFactory.observe (fun t => first t cs) reads ⟨k,x⟩ ≠
      RaiseFactory.observe (fun t => first t cs) reads ⟨k,y⟩ ↔
    x ≠ y ∧ (first k cs = none ∨ ∃ i, first k cs = some i ∧ reads i = true) :=
  RaiseFactory.edit _ _ _ _ _

#print axioms swap
#print axioms message
end Sigfactory.RescueOrder
