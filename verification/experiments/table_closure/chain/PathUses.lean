namespace Chain.PathUses
variable {R : Type}

theorem bounds (paths : List (List R)) (accepted : R → Prop)
    (p : List R) (hp : p ∈ paths) :
    ((∀ q ∈ paths, ∀ r ∈ q, accepted r) → ∃ q ∈ paths, ∀ r ∈ q, accepted r) ∧
    ((∃ q ∈ paths, ∀ r ∈ q, accepted r) → ∀ r, (∀ q ∈ paths, r ∈ q) → accepted r) := by
  constructor
  · exact fun h => ⟨p, hp, h p hp⟩
  · rintro ⟨q, hq, h⟩ r hr
    exact h r (hr q hq)

#print axioms bounds
end Chain.PathUses
