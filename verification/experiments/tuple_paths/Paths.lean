namespace Paths

inductive Value where
  | absent
  | falsity
  | row
  | other
  deriving DecidableEq

open Value

def optionalRow (v : Value) : Prop := v = absent ∨ v = row

def truthy (v : Value) : Prop := v ≠ absent ∧ v ≠ falsity

instance (v : Value) : Decidable (truthy v) := by
  unfold truthy
  infer_instance

def fill (cached fresh : Value) := if truthy cached then cached else fresh

theorem afterGuard (v : Value) (shape : optionalRow v)
    (continued : truthy v) : v = row :=
  shape.resolve_left continued.1

theorem cacheStep (cached fresh : Value) (shape : optionalRow cached)
    (onMiss : ¬ truthy cached → fresh = row) :
    fill cached fresh = row := by
  unfold fill
  split
  · exact afterGuard cached shape ‹_›
  · exact onMiss ‹_›

-- Each step records the result of one normal invocation.
-- The selected result must be a row only when the cache misses.
inductive Steps : Value → List Value → Prop where
  | stop (v) : Steps v []
  | step (v fresh : Value) (rest : List Value)
      (miss : ¬ truthy v → fresh = row)
      (tail : Steps (fill v fresh) rest) :
      Steps v (fill v fresh :: rest)

theorem allRows {v results} (run : Steps v results) (start : optionalRow v) :
    ∀ x ∈ results, x = row := by
  induction run with
  | stop => simp
  | step v fresh rest miss tail ih =>
    have h := cacheStep v fresh start miss
    intro x hx
    rcases List.mem_cons.mp hx with rfl | member
    · exact h
    · exact ih (Or.inr h) x member

example : fill other row = other := by decide
example : fill absent other = other := by decide

end Paths
