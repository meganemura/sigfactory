import CallbackRoot

namespace CallbackSnapshot
open CallbackRoot

structure Entry where
  identity : Nat
  positive : List (List Nat)
  negative : List (List Nat)
  deriving DecidableEq

def enabled (action : Nat) (e : Entry) :=
  e.positive.all (fun xs => xs.contains action) &&
    !(e.negative.any (fun xs => xs.contains action))

def plan (action : Nat) (effects : Nat → Step) (entries : List Entry) :=
  (entries.filter (enabled action)).map fun e => effects e.identity

def reusable (old current : List Entry) := decide (old = current)

theorem transfer (old current : List Entry) (same : reusable old current = true)
    (action : Nat) (effects : Nat → Step)
    (prior : initialized (plan action effects old) = true) :
    Reaches (plan action effects current) false true ∧
      ¬ Reaches (plan action effects current) false false := by
  simp [reusable] at same
  subst current
  exact (criterion _).mp prior

theorem invalidate (old current : List Entry) :
    reusable old current = false ↔ old ≠ current := by simp [reusable]

#print axioms transfer
#print axioms invalidate
end CallbackSnapshot
