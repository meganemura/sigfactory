namespace Chain.Sharing

variable {Target Key Group Tag : Type}

def Direct (needs : Target → Key → Prop) (fixed : Target → Tag → Prop)
    (s : Key → Tag → Prop) (x : Target) (t : Tag) :=
  fixed x t ∨ ∃ k, needs x k ∧ s k t

def Shared (needs : Target → Key → Prop) (fixed : Target → Tag → Prop)
    (g : Key → Group) (s : Key → Tag → Prop) (x : Target) (t : Tag) :=
  fixed x t ∨ ∃ k j, needs x k ∧ g k = g j ∧ s j t

theorem exactPartition (needs : Target → Key → Prop) (fixed : Target → Tag → Prop)
    (fresh : ∀ x, ∃ t, ¬ fixed x t) (g : Key → Group) :
    (∀ s x t, Shared needs fixed g s x t ↔ Direct needs fixed s x t) ↔
    (∀ k j, g k = g j → ∀ x, needs x k → needs x j) := by
  constructor
  · intro same k j eq x use
    obtain ⟨t, outside⟩ := fresh x
    have h := (same (fun i _ => i = j) x t).mp (.inr ⟨k, j, use, eq, rfl⟩)
    rcases h with clash | ⟨i, hi, rfl⟩
    · exact False.elim (outside clash)
    · exact hi
  · intro closed s x t
    constructor
    · rintro (lit | ⟨k, j, use, eq, tag⟩)
      · exact .inl lit
      · exact .inr ⟨j, closed k j eq x use, tag⟩
    · rintro (lit | ⟨k, use, tag⟩)
      · exact .inl lit
      · exact .inr ⟨k, k, use, rfl, tag⟩

#print axioms exactPartition
end Chain.Sharing
