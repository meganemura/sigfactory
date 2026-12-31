import Growing

namespace ArrayPredicate

variable {α : Type}

def mass (weight : α → Nat) (xs : List α) := (xs.map weight).sum

-- Count pending occurrences, even if several refer to the same object.
theorem pending_drop {weight : α → Nat} {x : α} {added : List α}
    (rest : List α) (smaller : mass weight added < weight x) :
    mass weight (rest ++ added) < mass weight (x :: rest) := by
  simp [mass] at smaller ⊢
  omega

theorem finite_visit (stop : Bool) (step : α → Step × List α) (weight : α → Nat)
    (decreases : ∀ x, mass weight (step x).2 < weight x)
    (xs : List α) : ∃ trace result, Visit stop step xs trace result := by
  cases xs with
  | nil => exact ⟨[], _, .done⟩
  | cons x rest =>
    match eq : step x with
    | (.escape v, _) => exact ⟨_, _, .escape eq⟩
    | (.give v, added) =>
      by_cases h : truth v = stop
      · exact ⟨_, _, .halt eq h⟩
      · obtain ⟨_, _, run⟩ := finite_visit stop step weight decreases (rest ++ added)
        exact ⟨_, _, .advance eq h run⟩
termination_by mass weight xs
decreasing_by
  have smaller := decreases x
  rw [eq] at smaller
  exact pending_drop rest smaller

theorem visit_bound {stop : Bool} {step : α → Step × List α} (weight : α → Nat)
    (decreases : ∀ x, mass weight (step x).2 < weight x)
    {xs trace result} (h : Visit stop step xs trace result) :
    trace.length ≤ mass weight xs := by
  induction h with
  | done => simp
  | @escape x xs v ys eq =>
    have smaller := decreases x
    rw [eq] at smaller
    simp [mass] at smaller ⊢
    omega
  | @halt x xs v ys eq _ =>
    have smaller := decreases x
    rw [eq] at smaller
    simp [mass] at smaller ⊢
    omega
  | @advance x xs v ys trace result eq _ _ ih =>
    have smaller := decreases x
    rw [eq] at smaller
    simp [mass] at smaller ih ⊢
    omega

-- Pruning may drop children without changing their order.
theorem pruned_decrease (weight : α → Nat) (x : α) {children added : List α}
    (size : weight x = mass weight children + 1)
    (kept : added.Sublist children) : mass weight added < weight x := by
  have le : mass weight added ≤ mass weight children := by
    clear size
    induction kept with
    | slnil => exact Nat.le_refl _
    | cons _ _ ih => simp [mass] at ih ⊢; omega
    | cons_cons _ _ ih => simp [mass] at ih ⊢; omega
  omega

-- A duplicate of any positive-weight child spends at least the unit margin.
theorem repeated_child (weight : α → Nat) (x child : α) (children : List α)
    (size : weight x = mass weight children + 1)
    (positive : 0 < weight child) :
    weight x ≤ mass weight (children ++ [child]) := by
  simp [mass] at size ⊢
  omega

end ArrayPredicate
