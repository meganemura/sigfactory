namespace Chain.Choice
variable {V : Type}

inductive Run (keep : V → Bool) (left right : V → Prop) : V → Prop where
  | skip {x} : left x → keep x = true → Run keep left right x
  | take {x y} : left x → keep x = false → right y → Run keep left right y

theorem exactResult (keep : V → Bool) (left right : V → Prop) (z : V) :
    Run keep left right z ↔
    (left z ∧ keep z = true) ∨ ((∃ x, left x ∧ keep x = false) ∧ right z) := by
  constructor
  · intro h
    cases h with
    | skip hx hk => exact .inl ⟨hx, hk⟩
    | take hx hk hy => exact .inr ⟨⟨_, hx, hk⟩, hy⟩
  · rintro (⟨h, hk⟩ | ⟨⟨x, hx, hk⟩, hy⟩)
    · exact .skip h hk
    · exact .take hx hk hy

theorem unique (a b : Bool → Bool) (f : a false = b false)
    (t : a true = b true) (x : Bool) : a x = b x := by
  cases x
  · exact f
  · exact t

#print axioms exactResult
#print axioms unique
end Chain.Choice
