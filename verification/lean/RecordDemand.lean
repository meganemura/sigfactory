import RecordMerge

namespace Sigfactory.RecordDemand
open RecordMerge

-- Pointwise independence, even if the base has no finite summary.
theorem dropBase (patch : List Cell) :
    (∀ p ∈ patch, ∀ a b, choose a p = choose b p) ↔ none ∉ patch := by
  constructor
  · intro h absent
    have bad := h none absent none (some 0)
    simp [choose] at bad
  · intro h p hp a b
    cases p with
    | none => exact False.elim (h hp)
    | some v => rfl

-- For a fixed patch, this is the exact recheck condition for the output cell.
theorem reuse (a b p : Cell) :
    choose a p = choose b p ↔ p.isSome = true ∨ a = b := by
  cases p <;> simp [choose]

#print axioms dropBase
#print axioms reuse
end Sigfactory.RecordDemand
