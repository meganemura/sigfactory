namespace Chain.CurrentStores

variable {V : Type}

inductive History (input : Option V → Prop) : Option V → Prop where
  | reset : History input none
  | assign {x} : input x → History input x
  | temporary {old x} : History input old → (input x ∨ x = old) → History input x
  | restore {old x} : History input old → History input x → History input old

theorem invariantBound (input : Option V → Prop) (model : V → Prop)
    (externalBound : ∀ v, input (some v) → model v)
    {x} (history : History input x) : ∀ v, x = some v → model v := by
  induction history with
  | reset => intro v h; contradiction
  | assign h =>
    intro v e
    subst_vars
    exact externalBound v h
  | temporary _ h ih =>
    intro v e
    cases h with
    | inl externalValue => exact externalBound v (e ▸ externalValue)
    | inr same => exact ih v (same.symm.trans e)
  | restore _ _ ih _ => exact ih

theorem copyAlone : ∃ x : Option Bool, x = x ∧ x ≠ some true ∧ x ≠ none :=
  ⟨some false, rfl, by decide, by decide⟩

#print axioms invariantBound
#print axioms copyAlone
end Chain.CurrentStores
