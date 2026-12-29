namespace Chain.QueryReturn

variable {V : Type}

inductive Stored (returns : Option V → Prop) : Option V → Prop where
  | fresh : Stored returns none
  | write {x} : returns x → Stored returns x
  | unchanged {x} : Stored returns x → Stored returns x

-- Every normal exit selects from a model-preserving relation or returns nil.
-- All writes to the same field must be covered by these exits.
theorem queryToField (model : V → Prop) (relation : List V → Prop)
    (returns : Option V → Prop)
    (preserves : ∀ rows, relation rows → ∀ x ∈ rows, model x)
    (tail : ∀ x, returns (some x) → ∃ rows, relation rows ∧ x ∈ rows)
    {value} (history : Stored returns value) :
    ∀ x, value = some x → model x := by
  induction history with
  | fresh => intro x h; contradiction
  | write exit =>
    intro x h
    rw [h] at exit
    obtain ⟨rows, ok, mem⟩ := tail x exit
    exact preserves rows ok x mem
  | unchanged _ ih => exact ih

#print axioms queryToField

theorem joinedField (model : V → Prop) (direct related : List V → Prop)
    (a : ∀ rows, direct rows → ∀ x ∈ rows, model x)
    (b : ∀ rows, related rows → ∀ x ∈ rows, model x)
    (returns : Option V → Prop)
    (arms : ∀ x, returns (some x) →
      (∃ rows, direct rows ∧ x ∈ rows) ∨ (∃ rows, related rows ∧ x ∈ rows))
    {value} (history : Stored returns value) :
    ∀ x, value = some x → model x := by
  apply queryToField model (fun rows => direct rows ∨ related rows) returns _ _ history
  · intro rows h
    exact h.elim (a rows) (b rows)
  · intro x hx
    rcases arms x hx with ⟨rows, h, mem⟩ | ⟨rows, h, mem⟩
    · exact ⟨rows, Or.inl h, mem⟩
    · exact ⟨rows, Or.inr h, mem⟩

#print axioms joinedField

theorem sharedHelper {I : Type} (model : V → Prop) (helper : Option V → Prop)
    (query : I → Option V → Prop)
    (contract : ∀ x, helper (some x) → model x)
    (queries : ∀ i x, query i (some x) → model x)
    (i : I) {value} (history : Stored (fun x => helper x ∨ query i x) value) :
    ∀ x, value = some x → model x := by
  induction history with
  | fresh => intro x h; contradiction
  | write exit =>
    intro x h
    subst_vars
    exact exit.elim (contract x) (queries i x)
  | unchanged _ ih => exact ih

-- A query write alone cannot establish the model of another write.
theorem mixedWrites :
    Stored (fun v => v = some true ∨ v = some false) (some false) ∧
    (some false : Option Bool) ≠ some true :=
  ⟨.write (.inr rfl), by decide⟩

#print axioms sharedHelper
#print axioms mixedWrites

-- Model or nil values only. A populated cache bypasses the provider.
theorem cachedHelper (model : V → Prop) (cache provider : Option V)
    (cached : ∀ x, cache = some x → model x)
    (supplied : ∀ x, provider = some x → model x) :
    ∀ x, (cache.or provider) = some x → model x := by
  cases cache with
  | none => exact supplied
  | some v => exact cached

#print axioms cachedHelper
end Chain.QueryReturn
