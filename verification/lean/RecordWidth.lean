import RecordMerge

namespace Sigfactory.RecordWidth
open RecordMerge

-- A field omitted from evidence has unknown presence and value.
inductive Evidence where
  | unlisted
  | absent
  | optional (values : List Nat)
  | required (values : List Nat)

def admits : Evidence → Cell → Prop
  | .unlisted, _ => True
  | .absent, v => v = none
  | .optional vs, v => v = none ∨ ∃ n ∈ vs, v = some n
  | .required vs, v => ∃ n ∈ vs, v = some n

-- A bounded summary is unavailable for an unlisted patch field.
def bound (base : List Cell) : Evidence → Option (List Cell)
  | .unlisted => none
  | .absent => some base
  | .optional vs => some (base ++ vs.map some)
  | .required vs => some (vs.map some)

theorem precise (base : List Cell) (nonempty : base ≠ []) (e out)
    (ok : bound base e = some out) (z : Cell) :
    z ∈ out ↔ ∃ b ∈ base, ∃ p, admits e p ∧ choose b p = z := by
  obtain ⟨x, hx⟩ := List.exists_mem_of_ne_nil base nonempty
  cases e <;> simp [bound] at ok <;> subst out <;>
    simp [admits, choose] <;> grind

theorem unlisted (b : Cell) (tag : Nat → Nat) (allowed : List Nat) :
    (∀ p, admits .unlisted p → KeywordResult.returns tag allowed (choose b p) = true) ↔
      ∀ n, tag n ∈ allowed := by
  constructor
  · intro h n
    simpa [KeywordResult.returns, choose] using h (some n) trivial
  · intro h p _
    simpa [KeywordResult.returns] using h ((choose b p).getD 0)

#print axioms precise
#print axioms unlisted
end Sigfactory.RecordWidth
