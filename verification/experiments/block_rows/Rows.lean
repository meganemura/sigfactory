import Std

namespace BlockRows

variable {V : Type}

-- One fallback per positional parameter. Required parameters use Ruby nil.
def bindRow : List V → List V → List V
  | [], _ => []
  | d :: ds, [] => d :: ds
  | _ :: ds, x :: xs => x :: bindRow ds xs

theorem width (defaults row : List V) :
    (bindRow defaults row).length = defaults.length := by
  induction defaults generalizing row with
  | nil => rfl
  | cons d ds ih => cases row <;> simp [bindRow, ih]

theorem position (defaults row : List V) (i : Nat) (within : i < defaults.length) :
    (bindRow defaults row)[i]? = row[i]?.orElse (fun _ => defaults[i]?) := by
  induction defaults generalizing row i with
  | nil => simp at within
  | cons d ds ih =>
    cases row with
    | nil => simp [bindRow]
    | cons x xs =>
      cases i with
      | zero => rfl
      | succ i =>
        simp at within
        simpa [bindRow] using ih xs i within

theorem typed (defaults row : List V) (i : Nat) (within : i < defaults.length)
    (p : V → Prop) (given : ∀ x, row[i]? = some x → p x)
    (missing : row.length ≤ i → ∀ x, defaults[i]? = some x → p x)
    (x : V) (selected : (bindRow defaults row)[i]? = some x) : p x := by
  rw [position defaults row i within] at selected
  cases h : row[i]? with
  | none =>
    rw [h] at selected
    exact missing (List.getElem?_eq_none_iff.mp h) x selected
  | some v =>
    rw [h] at selected
    exact given x (h.trans selected)

-- Once width is known, defaults cannot affect any bound position.
theorem complete_row (defaults row : List V) (same : row.length = defaults.length) :
    bindRow defaults row = row := by
  induction defaults generalizing row with
  | nil => cases row <;> simp_all [bindRow]
  | cons d ds ih =>
    cases row with
    | nil => simp at same
    | cons x xs =>
      simp at same
      simp [bindRow, ih xs same]

end BlockRows
