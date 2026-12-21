import ScalarReader

namespace ReaderObservation
open Columns ScalarReader Lookup

-- Contract for standard Active Support predicates on decoded datetimes.
-- Missing execution evidence is distinct from a successful nil result.
inductive Query where
  | present | blank | negate
  deriving DecidableEq

def ask (q : Query) (positive : Bool) :=
  match q with
  | .present => positive
  | .blank | .negate => !positive

def positive : Value → Bool
  | .null => false
  | .flag b => b
  | .time _ | .zoned _ => true

def observe (q : Query) (x : Option Value) := x.map (fun y => ask q (positive y))

def nonNull : Cell → Bool
  | .null => false
  | _ => true

theorem temporal (q : Query) (nullable : Bool) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (aware : Bool) (other : Option Value) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (ok : ∀ r ∈ rows, valid .datetime nullable r.value) :
    observe q (invoke chain reader .datetime aware (.loaded row.value) other) =
      some (ask q (nonNull row.value)) := by
  obtain ⟨x, run, family, nulls⟩ :=
    checked .datetime nullable reader evidence hit chain fit aware other rows key row found ok
  rw [run]
  have same : positive x = nonNull row.value := by
    cases x <;> cases h : row.value <;> simp_all [allowed, positive, nonNull]
  simp [observe, same]

-- Equality of this observation is exactly agreement on nullness.
theorem preserved (q : Query) (a b : Cell) (za zb na nb : Bool)
    (ha : valid .datetime na a) (hb : valid .datetime nb b) :
    observe q (decode .datetime za a) = observe q (decode .datetime zb b) ↔
    nonNull a = nonNull b := by
  have one (x : Cell) (z n : Bool) (h : valid .datetime n x) :
      observe q (decode .datetime z x) = some (ask q (nonNull x)) := by
    cases x <;> cases z <;> simp_all [valid, decode, observe, positive, nonNull]
  rw [one a za na ha, one b zb nb hb]
  cases q <;> simp [ask]

-- A nullable boolean distinguishes non-null false from true.
example : nonNull (.integer 0) = nonNull (.integer 1) ∧
    observe .negate (decode .boolean false (.integer 0)) ≠
    observe .negate (decode .boolean false (.integer 1)) := by decide

#print axioms temporal
#print axioms preserved

-- Standard integer blank? is false even for zero. Restrict to an
-- integer declaration: non-null empty strings can still be blank.
theorem integral (q : Query) (d : Decl) (integer : d.kind = .integer) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (v : MethodInput.Values) (other : Nat) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (ok : ∀ r ∈ rows, conforms (compile d) r.value)
    (present : Nat → Bool)
    (nilAbsent : present v.nilRef = false)
    (intPresent : ∀ i, present (v.int i) = true) :
    ask q (present (GeneratedReader.invoke v chain reader (.loaded row.value) other)) =
      ask q (nonNull row.value) := by
  have resolved := PartialLookup.sound fit hit
  have h := (schema d row.value).mpr (ok row (selected found).1)
  cases c : row.value <;> simp_all [Columns.accepts, GeneratedReader.invoke,
    GeneratedReader.decode, nonNull]

#print axioms integral
end ReaderObservation
