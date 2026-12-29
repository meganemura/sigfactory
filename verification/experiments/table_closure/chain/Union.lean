namespace Chain.Union

variable {Key Tag : Type}

structure Formula (Key Tag : Type) where
  fixed : Tag → Prop
  needs : Key → Prop

def Result (f : Formula Key Tag) (s : Key → Tag → Prop) (t : Tag) :=
  f.fixed t ∨ ∃ k, f.needs k ∧ s k t

def Extends (known : Key → Prop) (s r : Key → Tag → Prop) :=
  ∀ k, known k → ∀ t, (s k t ↔ r k t)

def Covered (f : Formula Key Tag) (known : Key → Prop) :=
  ∀ k, f.needs k → known k

-- Only the contract values actually used by this formula matter.
theorem stable {f : Formula Key Tag} {known : Key → Prop} {s r : Key → Tag → Prop}
    (h : Covered f known) (e : Extends known s r) (t : Tag) :
    Result f s t ↔ Result f r t := by
  constructor
  · rintro (lit | ⟨k, use, x⟩)
    · exact .inl lit
    · exact .inr ⟨k, use, (e k (h k use) t).mp x⟩
  · rintro (lit | ⟨k, use, x⟩)
    · exact .inl lit
    · exact .inr ⟨k, use, (e k (h k use) t).mpr x⟩

-- A missing input can contribute any requested tag. Replace its
-- assignment with a singleton, preserving nonemptiness and upper caps.
theorem possible {f : Formula Key Tag} {known : Key → Prop} {k : Key}
    (use : f.needs k) (missing : ¬ known k) (s : Key → Tag → Prop) (t : Tag) :
    ∃ r, Extends known s r ∧ Result f r t ∧
      (∀ i, i ≠ k → r i = s i) ∧ (∀ x, r k x ↔ x = t) := by
  classical
  refine ⟨fun i => if i = k then (fun x => x = t) else s i, ?_, ?_, ?_, ?_⟩
  · intro i hi v
    have ne : i ≠ k := fun h => missing (h ▸ hi)
    simp [ne]
  · exact .inr ⟨k, use, by simp⟩
  · intro i ne
    simp [ne]
  · simp

theorem properBound {f : Formula Key Tag} {known : Key → Prop} {s : Key → Tag → Prop}
    {bound : Tag → Prop} (proper : ∃ t, ¬ bound t)
    (sound : ∀ r, Extends known s r → ∀ t, Result f r t → bound t) :
    Covered f known := by
  intro k use
  apply Classical.byContradiction
  intro missing
  obtain ⟨t, outside⟩ := proper
  obtain ⟨r, e, h, _⟩ := possible use missing s t
  exact outside (sound r e t h)

-- If evidence already bounds an input, its exact set need not be chosen.
-- The largest admissible assignment attains the worst case.
def Within (s u : Key → Tag → Prop) := ∀ k t, s k t → u k t

theorem sufficientAndNecessary (f : Formula Key Tag) (u : Key → Tag → Prop)
    (bound : Tag → Prop) :
    (∀ s, Within s u → ∀ t, Result f s t → bound t) ↔
    ((∀ t, f.fixed t → bound t) ∧ (∀ k, f.needs k → ∀ t, u k t → bound t)) := by
  constructor
  · intro h
    have max := h u (fun _ _ x => x)
    exact ⟨fun t x => max t (.inl x), fun k use t x => max t (.inr ⟨k, use, x⟩)⟩
  · rintro ⟨lit, input⟩ s ok t (x | ⟨k, use, x⟩)
    · exact lit t x
    · exact input k use t (ok k t x)

#print axioms sufficientAndNecessary
#print axioms stable
#print axioms possible
#print axioms properBound
end Chain.Union
