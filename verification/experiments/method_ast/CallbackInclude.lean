namespace CallbackInclude

def fresh : List Nat → List Nat → List Nat
  | _, [] => []
  | seen, m :: ms =>
    if m ∈ seen then fresh seen ms else m :: fresh (m :: seen) ms

def order (groups : List (List Nat)) := fresh [] (groups.flatMap List.reverse)

theorem exact (seen ms : List Nat) (m : Nat) :
    m ∈ fresh seen ms ↔ m ∈ ms ∧ m ∉ seen := by
  induction ms generalizing seen with
  | nil => simp [fresh]
  | cons x xs ih =>
    by_cases h : x ∈ seen <;> simp [fresh, h, ih] <;> grind

theorem once (seen ms : List Nat) : (fresh seen ms).Nodup := by
  induction ms generalizing seen with
  | nil => simp [fresh]
  | cons x xs ih =>
    by_cases h : x ∈ seen <;> simp [fresh, h, ih, exact]

theorem groups (seen a b : List Nat) :
    fresh seen (a ++ b) = fresh seen a ++ fresh (a ++ seen) b := by
  have ext (l r xs : List Nat) (same : ∀ x, x ∈ l ↔ x ∈ r) : fresh l xs = fresh r xs := by
    induction xs generalizing l r with
    | nil => rfl
    | cons x xs ih =>
      by_cases h : x ∈ l
      · simp [fresh, h, (same x).mp h, ih l r same]
      · have hn : x ∉ r := fun hr => h ((same x).mpr hr)
        simp [fresh, h, hn]
        apply ih
        intro y
        simp [same]
  induction a generalizing seen with
  | nil => simp [fresh]
  | cons x xs ih =>
    by_cases h : x ∈ seen
    · simp only [List.cons_append, fresh, ite_eq_left h, ih]
      rw [ext (xs ++ seen) (x :: (xs ++ seen)) b (by intro y; simp; grind)]
    · simp only [List.cons_append, fresh, ite_eq_right h, ih]
      rw [ext (xs ++ x :: seen) (x :: (xs ++ seen)) b (by intro y; simp; grind)]

#print axioms once
#print axioms groups
end CallbackInclude
