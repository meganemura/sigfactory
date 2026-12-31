namespace Shop.Observation

abbrev Value := Option Bool

def truth (v : Value) : Bool := v == some true
def collapse (v : Value) : Value := some (truth v)

theorem exact_observer {α : Type} (f : Value → α) :
    (∀ v, f (collapse v) = f v) ↔ f none = f (some false) := by
  constructor
  · intro h
    exact (h none).symm
  · intro h v
    cases v with
    | none => exact h.symm
    | some b => cases b <;> rfl

-- Record the decision at each visited position. A consumer can stop at
-- either decision, or visit every position.
def visits (f : Value → Bool) (stop : Option Bool) : List Value → List Bool
  | [] => []
  | x :: xs =>
    let b := f x
    b :: (if stop = some b then [] else visits f stop xs)

theorem exact_visits (f : Value → Bool) (stop : Option Bool) :
    (∀ xs, visits f stop (xs.map collapse) = visits f stop xs) ↔
      f none = f (some false) := by
  constructor
  · intro h
    have same := h [none]
    simp [visits, collapse, truth] at same
    exact same.symm
  · intro h xs
    induction xs with
    | nil => rfl
    | cons x xs ih => simp only [List.map_cons, visits, (exact_observer f).mpr h x, ih]

theorem truth_visits (stop : Option Bool) (xs : List Value) :
    visits truth stop (xs.map collapse) = visits truth stop xs :=
  (exact_visits truth stop).mpr rfl xs

example (stop : Option Bool) :
    visits (· != some false) stop [none] ≠ visits (· != some false) stop [some false] := by
  simp [visits]

end Shop.Observation
