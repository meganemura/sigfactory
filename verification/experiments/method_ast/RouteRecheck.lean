import RouteSnapshot

namespace RouteRecheck
open RouteSnapshot ResourceProjection RouteCapture

inductive Verdict where
  | unavailable | insufficient | reused | renewed
  deriving DecidableEq

def review (source live : Option Table) : Verdict :=
  match live with
  | none => .unavailable
  | some t =>
    if covers (families t) then
      if source = some t then .reused else .renewed
    else .insufficient

theorem accepted (source live : Option Table) :
    (review source live = .reused ∨ review source live = .renewed) ↔
      ∃ t, live = some t ∧ families t ≠ [] ∧
        ∀ paths ∈ families t, paths ≠ [] ∧ ∀ p ∈ paths, ∀ q b,
          CallbackRoot.initialized [step (param p q b)] = true := by
  cases live with
  | none => simp [review]
  | some t =>
    by_cases h : source = some t <;> simp [review, h, ← criterion] <;>
      cases e : covers (families t) <;> simp [e]

theorem unchanged (source t : Table) :
    review (some source) (some t) = .reused ↔ reuse source (some t) = true := by
  by_cases h : source = t
  · subst t
    cases e : covers (families source) <;> simp [review, reuse, e]
  · cases e : covers (families t) <;> simp [review, reuse, h, e]

#print axioms accepted
#print axioms unchanged
end RouteRecheck
