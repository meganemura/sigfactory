import GeneratedReader

namespace LiteralObservation
open Columns Lookup

-- Content equality on homogeneous integer or UTF-8 string literals.
-- Absence from the selected column never matches a non-null literal.
def matchesLiteral {α : Type} [DecidableEq α] (target : α) (x : Option α) : Bool :=
  decide (x = some target)

theorem exactResult {α : Type} [DecidableEq α] (target : α) (a b : Option α) :
    matchesLiteral target a = matchesLiteral target b ↔
      (a = some target ∧ b = some target) ∨
      (a ≠ some target ∧ b ≠ some target) := by
  unfold matchesLiteral
  by_cases ha : a = some target <;> by_cases hb : b = some target <;> simp [ha, hb]

-- Changing the target affects precisely the old and new matches.
theorem changedTarget {α : Type} [DecidableEq α] (a b : α) (x : Option α) (diff : a ≠ b) :
    matchesLiteral a x ≠ matchesLiteral b x ↔ x = some a ∨ x = some b := by
  unfold matchesLiteral
  by_cases ha : x = some a
  · subst x; simp [diff]
  · simp [ha]

-- Reducing a comparison to content requires the concrete comparator
-- contract in addition to the reader's tag.
theorem fromReader {α : Type} [DecidableEq α] (target : α)
    (project : Cell → Option α) (cmp : Nat → Bool)
    (d : Decl) (reader : Nat) (evidence : List (Option Slot))
    (hit : PartialLookup.winner evidence = some reader)
    (chain : List Slot) (fit : PartialLookup.Fits evidence chain)
    (v : MethodInput.Values) (other : Nat) (rows : List Row) (key : Option Nat)
    (row : Row) (found : select rows key = some row)
    (valid : ∀ r ∈ rows, conforms (compile d) r.value)
    (contract : ∀ c, Columns.accepts d c → cmp (GeneratedReader.decode v c) =
      matchesLiteral target (project c)) :
    cmp (GeneratedReader.invoke v chain reader (.loaded row.value) other) =
      matchesLiteral target (project row.value) := by
  have resolved := PartialLookup.sound fit hit
  have ok := (schema d row.value).mpr (valid row (selected found).1)
  simpa [GeneratedReader.invoke, resolved] using contract row.value ok

example : matchesLiteral "paid" (some "sent") = matchesLiteral "paid" none := by decide
example : matchesLiteral "paid" (some "sent") ≠ matchesLiteral "paid" (some "paid") := by decide
#print axioms exactResult
#print axioms changedTarget
#print axioms fromReader
end LiteralObservation
