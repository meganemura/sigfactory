import Admission
namespace LiteralRead

-- The detector sees the entire store at both checkpoints.
def BetweenSafe (tag : String) (s : Store) (es : List Edit) : Prop :=
  ∀ a b, es = a ++ b → ∀ path t, lookup (run s a) path = some t → t = tag

theorem checkpoints (judge : Store → Store → Bool) (s : Store)
    (tag other : String) (different : other ≠ tag)
    (sound : ∀ es, judge s (run s es) = true → BetweenSafe tag s es) :
    judge s s = false := by
  let a : List Edit := [(0, some other)]
  let b : List Edit := [(0, s 0)]
  have same : run s (a ++ b) = s := by
    funext i
    by_cases h : i = 0 <;> simp [run, a, b, h]
  cases h : judge s s with
  | false => rfl
  | true =>
    have ok := sound (a ++ b) (by rw [same,h])
    exact (different (ok a b rfl [0] other (by simp [lookup, run, a]))).elim

-- A snapshot can instead establish the initial bindings for future reads.
theorem suffix_safe (s : Store) (tag : String) (es : List Edit)
    (start : Compatible tag s)
    (writes : ∀ i t, (i, some t) ∈ es → t = tag) :
    BetweenSafe tag s es := by
  intro a b eq path t hit
  apply successful tag (run s a) path _ t hit
  apply preserve tag s a start
  intro i v hv
  exact writes i v (by simp [eq, hv])

#print axioms checkpoints
#print axioms suffix_safe
end LiteralRead

namespace LiteralRead
theorem prefix_exact (tag : String) (s : Store) (es : List Edit) :
    BetweenSafe tag s es ↔ Compatible tag s ∧
      ∀ i t, (i, some t) ∈ es → t = tag := by
  constructor
  · intro safe
    constructor
    · intro i t ht
      exact safe [] es rfl [i] t (by simp [run, lookup, ht])
    · intro i t ht
      obtain ⟨a,b,h⟩ := List.append_of_mem ht
      have last (x : Store) (p : List Edit) :
          run x (p ++ [(i, some t)]) i = some t := by
        induction p generalizing x with
        | nil => simp [run]
        | cons e rest ih => exact ih _
      exact safe (a ++ [(i, some t)]) b (by simp [h]) [i] t (by simp [lookup,last])
  · rintro ⟨hs, hw⟩
    exact suffix_safe s tag es hs hw

#print axioms prefix_exact
end LiteralRead
