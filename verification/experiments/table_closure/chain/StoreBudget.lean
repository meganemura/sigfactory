namespace Chain.StoreBudget
variable {W : Type}

def Ready (need known : W → Prop) := ∀ w, need w → known w

theorem pair (a b : W) (known : W → Prop) :
    Ready (fun w => w = a ∨ w = b) known ↔ known a ∧ known b := by
  constructor
  · exact fun h => ⟨h a (.inl rfl), h b (.inr rfl)⟩
  · rintro ⟨ha, hb⟩ w (rfl | rfl)
    · exact ha
    · exact hb

theorem missing (a b : W) (different : a ≠ b) :
    ¬ Ready (fun w => w = a ∨ w = b) (fun w => w = a) := by
  intro h
  exact different ((pair a b _).mp h).2.symm

#print axioms pair
#print axioms missing
end Chain.StoreBudget
