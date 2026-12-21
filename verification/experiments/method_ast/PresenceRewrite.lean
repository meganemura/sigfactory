import ReaderObservation

namespace PresenceRewrite
open ReaderObservation Columns ScalarReader Lookup

-- The replacement uses only the nil tag and a possible negation.
def replacement (q : Query) (isNil : Bool) :=
  match q with
  | .present => !isNil
  | .blank | .negate => isNil

theorem temporal (q : Query) (nullable : Bool) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (aware : Bool) (other : Option Value) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (ok : ∀ r ∈ rows, valid .datetime nullable r.value) :
    let result := invoke chain reader .datetime aware (.loaded row.value) other
    observe q result = result.map (fun x => replacement q (x == .null)) := by
  have orig := ReaderObservation.temporal q nullable reader evidence hit chain fit aware other rows key row found ok
  obtain ⟨x, run, _, nulls⟩ :=
    checked .datetime nullable reader evidence hit chain fit aware other rows key row found ok
  dsimp only
  rw [orig, run]
  cases q <;> cases x <;> cases h : row.value <;>
    simp_all [replacement, ask, nonNull]

theorem integral (q : Query) (d : Decl) (integer : d.kind = .integer) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (v : MethodInput.Values) (other : Nat) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (ok : ∀ r ∈ rows, conforms (compile d) r.value)
    (present : Nat → Bool)
    (nilAbsent : present v.nilRef = false)
    (intPresent : ∀ i, present (v.int i) = true) :
    let result := GeneratedReader.invoke v chain reader (.loaded row.value) other
    ask q (present result) = replacement q (v.tag result == .null) := by
  have orig := ReaderObservation.integral q d integer reader evidence hit chain fit v other rows key row found ok present nilAbsent intPresent
  dsimp only
  rw [orig]
  have valid := (schema d row.value).mpr (ok row (selected found).1)
  have nilTag := (v.nilTag v.nilRef).mpr rfl
  cases q <;> cases h : row.value <;>
    simp_all [GeneratedReader.invoke, PartialLookup.sound fit hit, GeneratedReader.decode,
      Columns.accepts, v.intTag, nonNull, ask, replacement]

#print axioms temporal
#print axioms integral
end PresenceRewrite
