import ConstantObservation

namespace EqualityDelta
open LiteralObservation

variable {α : Type} [DecidableEq α]

def witnesses (a b : α) : List (Option α × Bool × Bool) :=
  if a = b then [] else [(some a, true, false), (some b, false, true)]

theorem complete (a b : α) (x : Option α) (old new : Bool) :
    (x, old, new) ∈ witnesses a b ↔
      matchesLiteral a x = old ∧ matchesLiteral b x = new ∧ old ≠ new := by
  by_cases eq : a = b
  · subst b
    simp [witnesses]
    grind
  by_cases left : x = some a
  · subst x
    simp [witnesses, matchesLiteral, eq]
    grind
  by_cases right : x = some b
  · subst x
    simp [witnesses, matchesLiteral, eq, Ne.symm eq]
    grind
  simp [witnesses, matchesLiteral, eq, left, right]
  grind

theorem observed (a b : α) (x : Option α) (before after : Bool)
    (p : matchesLiteral a x = before) (q : matchesLiteral b x = after) :
    before ≠ after ↔ (x, before, after) ∈ witnesses a b := by
  simp [complete, p, q]

#print axioms complete
#print axioms observed
end EqualityDelta
