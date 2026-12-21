import Negation
import ScalarReader

namespace BooleanObservation
open Lookup Columns

def ruby : ScalarReader.Value → Truthiness.Value
  | .null => .nil
  | .flag false => .falseValue
  | .flag true => .trueValue
  | .time _ | .zoned _ => .other 0

def isTrueCell : Cell → Bool
  | .integer n => n == 1
  | _ => false

def result (c : Cell) : Truthiness.Value :=
  if isTrueCell c then .falseValue else .trueValue

def run (chains : ScalarReader.Value → List Slot) (custom : Truthiness.Value)
    (x : Option ScalarReader.Value) :=
  x.bind fun value => Negation.invoke (chains value) (ruby value) custom

theorem checked (nullable : Bool) (reader : Nat)
    (evidence : List (Option Slot)) (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (other : Option ScalarReader.Value) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (ok : ∀ r ∈ rows, ScalarReader.valid .boolean nullable r.value)
    (chains : ScalarReader.Value → List Slot) (custom : Truthiness.Value)
    (dispatch : ∀ x, ScalarReader.decode .boolean false row.value = some x →
      ∃ i, accepts (chains x) i 0 = true) :
    run chains custom (ScalarReader.invoke chain reader .boolean false (.loaded row.value) other) =
      some (result row.value) := by
  have resolved := PartialLookup.sound fit hit
  have valid := ok row (selected found).1
  obtain ⟨x, decoded, _⟩ := ScalarReader.typed .boolean nullable false row.value valid
  obtain ⟨i, standard⟩ := dispatch x decoded
  simp only [ScalarReader.invoke, resolved, if_true, decoded, run, Option.bind_some,
    Negation.standard standard]
  cases h : row.value with
  | null => simp [h, ScalarReader.decode] at decoded; subst x; rfl
  | varchar => simp [h, ScalarReader.valid] at valid
  | integer n =>
    simp [h, ScalarReader.valid] at valid
    rcases valid with rfl | rfl <;> simp [h, ScalarReader.decode] at decoded <;> subst x <;> rfl

theorem preserved (a b : Cell) :
    result a = result b ↔ (a = .integer 1 ↔ b = .integer 1) := by
  unfold result
  have iffTrue (c : Cell) : isTrueCell c = true ↔ c = .integer 1 := by cases c <;> simp [isTrueCell]
  rw [← iffTrue a, ← iffTrue b]
  cases isTrueCell a <;> cases isTrueCell b <;> decide

-- Use only after both executions discharge checked. No observation
-- is inferred for failed loads or unsupported representations.
theorem compareRuns (a b : Cell) (before after : Option Truthiness.Value)
    (left : before = some (result a)) (right : after = some (result b)) :
    before = after ↔ (a = .integer 1 ↔ b = .integer 1) := by
  rw [left, right, Option.some.injEq, preserved]

example : result .null = result (.integer 0) := rfl
example : result (.integer 1) ≠ result (.integer 0) := by decide
example : run (fun _ => [.body 2, .body 0]) (.text "custom") (some .null) =
    some (.text "custom") := rfl

#print axioms checked
#print axioms preserved
end BooleanObservation
