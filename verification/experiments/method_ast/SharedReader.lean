import ScalarReader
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
theorem scalar (kind : ScalarReader.Kind) (nullable aware : Bool) (reader : Nat)
    (rows : List Row) (key : Option Nat) (row : Row)
    (found : select rows key = some row)
    (valid : ∀ r ∈ rows, ScalarReader.valid kind nullable r.value)
    (p q : List (Option Slot)) (left right : List Slot)
    (hp : PartialLookup.winner p = some reader) (hq : PartialLookup.winner q = some reader)
    (lp : PartialLookup.Fits p left) (rq : PartialLookup.Fits q right)
    (a b : Option ScalarReader.Value) :
    ∃ x, ScalarReader.invoke left reader kind aware (.loaded row.value) a = some x ∧
      ScalarReader.invoke right reader kind aware (.loaded row.value) b = some x ∧
      ScalarReader.allowed kind nullable x ∧ (x = .null ↔ row.value = .null) := by
  obtain ⟨x, dec, typed, nulls⟩ :=
    ScalarReader.typed kind nullable aware row.value (valid row (selected found).1)
  refine ⟨x, ?_, ?_, typed, nulls⟩ <;>
    simp [ScalarReader.invoke, PartialLookup.sound lp hp, PartialLookup.sound rq hq, dec]

theorem timeMode (ticks : Int) (a b : Bool) :
    ScalarReader.decode .datetime a (.integer ticks) =
    ScalarReader.decode .datetime b (.integer ticks) ↔ a = b := by
  cases a <;> cases b <;> simp [ScalarReader.decode]

#print axioms scalar
#print axioms timeMode
end SharedReader
