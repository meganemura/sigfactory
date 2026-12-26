import FormatEncoder

namespace Sigfactory.EncoderReuse
open FormatEncoder

-- A quiet step can change unrelated application state. An observed
-- invalidation may replace the entire dependency, even on failure.
inductive Event (α : Type) where
  | quiet
  | write (after : α)

def step {α : Type} (s : Nat × α) : Event α → Nat × α
  | .quiet => s
  | .write after => (s.1 + 1, after)

theorem clock {α : Type} (events : List (Event α)) (s : Nat × α) :
    s.1 ≤ (events.foldl step s).1 := by
  refine List.foldlRecOn (motive := fun state => s.1 ≤ state.1) events step (Nat.le_refl _) ?_
  intro state ih e _
  apply Nat.le_trans ih
  cases e <;> simp [step]

theorem unchanged {α : Type} (events : List (Event α)) (s : Nat × α)
    (same : (events.foldl step s).1 = s.1) : events.foldl step s = s := by
  induction events generalizing s with
  | nil => rfl
  | cons e es ih =>
    cases e with
    | quiet => exact ih s same
    | write after =>
      have h := clock es (step s (.write after))
      rw [List.foldl_cons] at same
      rw [same] at h
      exact False.elim (Nat.not_succ_le_self _ h)

theorem reuse (events : List (Event Registry)) (s : Nat × Registry) (r : Route)
    (trusted : standard s.2 r = true)
    (same : (events.foldl step s).1 = s.1) :
    standard (events.foldl step s).2 r = true := by
  rw [unchanged events s same]
  exact trusted

-- Restoring the old value never revives an earlier ticket.
example (s t : Registry) (n : Nat) :
    ([Event.write t, .write s].foldl step (n,s)).1 ≠ n := by simp [step]; omega
#print axioms reuse
end Sigfactory.EncoderReuse
