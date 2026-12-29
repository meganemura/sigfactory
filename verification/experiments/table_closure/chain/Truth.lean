namespace Chain.Truth
variable {V : Type}

def short (test : V → Bool) (x y : V) := if test x then x else y

theorem filter (test : V → Bool) (left right : V → Prop)
    {x y : V} (hx : left x) (hy : right y) :
    let z := short test x y
    (left z ∧ test z = true) ∨ right z := by
  unfold short
  split
  · exact .inl ⟨hx, by assumption⟩
  · exact .inr hy

theorem reject {needed result candidate : V → Prop}
    (bound : ∀ x, needed x → result x)
    (gap : ∃ x, needed x ∧ ¬ candidate x) :
    ¬ (∀ x, result x → candidate x) := by
  obtain ⟨x, hx, absent⟩ := gap
  exact fun h => absent (h x (bound x hx))

#print axioms filter
#print axioms reject
end Chain.Truth
