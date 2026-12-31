namespace Minimum

-- A measured file contributes its full list or no predictions.
-- When the observed masks are exactly the supersets of a requirement,
-- any successful choice must pay for every required site.
variable {A : Type}

def cost (selected : A → Bool) : List A → Nat
  | [] => 0
  | x :: xs => (if selected x then 1 else 0) + cost selected xs

theorem lowerBound (need selected : A → Bool) (sites : List A)
    (covers : ∀ a, need a = true → selected a = true) :
    cost need sites ≤ cost selected sites := by
  induction sites with
  | nil => simp [cost]
  | cons a xs ih =>
    simp only [cost]
    apply Nat.add_le_add _ ih
    cases h : need a with
    | false => simp
    | true => simp [covers a h]

-- A file contributes once. Costs need not be shared across files.
def total (p : A → Bool) (weight : A → Nat) : List A → Nat
  | [] => 0
  | x :: xs => (if p x then weight x else 0) + total p weight xs

theorem allNeeded (chosen : A → Bool) (gain : A → Nat) (files : List A)
    (positive : ∀ a ∈ files, 0 < gain a)
    (full : total chosen gain files = total (fun _ => true) gain files) :
    ∀ a ∈ files, chosen a = true := by
  have bound (xs : List A) : total chosen gain xs ≤ total (fun _ => true) gain xs := by
    induction xs with
    | nil => simp [total]
    | cons a rest ih =>
      simp only [total]
      apply Nat.add_le_add _ ih
      cases chosen a <;> simp
  induction files with
  | nil => simp
  | cons a rest ih =>
    have h := positive a (by simp)
    have b := bound rest
    cases ha : chosen a with
    | false =>
      simp [total, ha] at full
      omega
    | true =>
      simp [total, ha] at full
      exact List.forall_mem_cons.mpr ⟨ha, ih (fun x hx => positive x (by simp [hx])) full⟩

end Minimum
