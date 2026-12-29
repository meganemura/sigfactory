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
end Chain.QueryReturn
