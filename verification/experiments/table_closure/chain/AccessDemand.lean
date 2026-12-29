namespace Chain.AccessDemand
variable {A R : Type}

def Fits (base : A → Prop) (supports : A → R → Prop) (rs : List R) (a : A) :=
  base a ∧ ∀ r ∈ rs, supports a r

theorem compression {base : A → Prop} {supports : A → R → Prop}
    {rs kept : List R} (subset : ∀ r ∈ kept, r ∈ rs)
    (covers : ∀ a, base a → ∀ r ∈ rs, ¬ supports a r →
      ∃ k ∈ kept, ¬ supports a k) (a : A) :
    Fits base supports rs a ↔ Fits base supports kept a := by
  constructor
  · exact fun h => ⟨h.1, fun r hr => h.2 r (subset r hr)⟩
  · intro h
    refine ⟨h.1, ?_⟩
    intro r hr
    apply Classical.byContradiction
    intro bad
    obtain ⟨k, hk, absent⟩ := covers a h.1 r hr bad
    exact absent (h.2 k hk)

theorem guarded {a : Option A} (supports : A → Prop)
    (h : ∀ x, a = some x → supports x) :
    a = none ∨ ∃ x, a = some x ∧ supports x := by
  cases a with
  | none => exact .inl rfl
  | some x => exact .inr ⟨x, rfl, h x rfl⟩

#print axioms compression
#print axioms guarded
end Chain.AccessDemand
