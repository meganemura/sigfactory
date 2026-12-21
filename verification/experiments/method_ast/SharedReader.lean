import BehavioralDiff
import GeneratedReader

namespace SharedReader
open BehavioralDiff GeneratedReader Lookup Columns

-- Direct projection preserves the value, including nil and blank strings.
theorem direct
    (reader : Nat) (d : Decl) (v : MethodInput.Values)
    (rows : List Row) (key : Option Nat) (row : Row)
    (found : select rows key = some row)
    (valid : ∀ r ∈ rows, conforms (compile d) r.value)
    (p q : List (Option Slot)) (left right : List Slot)
    (hp : PartialLookup.winner p = some reader) (hq : PartialLookup.winner q = some reader)
    (lp : PartialLookup.Fits p left) (rq : PartialLookup.Fits q right)
    (otherLeft otherRight : Nat) :
    let x := invoke v left reader (.loaded row.value) otherLeft
    let y := invoke v right reader (.loaded row.value) otherRight
    v.has (output d) x ∧ x = y := by
  dsimp only
  refine ⟨checked reader d p hp left lp v otherLeft rows key row found valid, ?_⟩
  simp only [invoke, PartialLookup.sound lp hp, PartialLookup.sound rq hq, ite_true]

#print axioms direct

-- The same pure predicate is used on both sides. No approximation of
-- whitespace or assumption that a non-null string is present.
theorem compare (a b : Expr) (same : restricted .boolean a b = [])
    (reader : Nat) (d : Decl) (v : MethodInput.Values)
    (rows : List Row) (key : Option Nat) (row : Row)
    (found : select rows key = some row)
    (valid : ∀ r ∈ rows, conforms (compile d) r.value)
    (p q : List (Option Slot)) (left right : List Slot)
    (hp : PartialLookup.winner p = some reader) (hq : PartialLookup.winner q = some reader)
    (lp : PartialLookup.Fits p left) (rq : PartialLookup.Fits q right)
    (otherLeft otherRight : Nat) (blank : Nat → Bool) :
    let x := invoke v left reader (.loaded row.value) otherLeft
    let y := invoke v right reader (.loaded row.value) otherRight
    v.has (output d) x ∧ x = y ∧ run a (some (blank x)) = run b (some (blank y)) := by
  dsimp only
  obtain ⟨typed, eq⟩ := direct reader d v rows key row found valid p q left right hp hq lp rq otherLeft otherRight
  refine ⟨typed, eq, ?_⟩
  rw [eq]
  exact preservedOn .boolean a b same _ rfl

#print axioms compare
end SharedReader
