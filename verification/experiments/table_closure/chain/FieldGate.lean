namespace Chain.FieldGate
variable {State V : Type}

theorem pass (field : State → Option V) (normal : Option V → Prop)
    (rejectNil : ¬ normal none) {s t : State}
    (prior : normal (field s)) (frame : field t = field s) :
    ∃ v, field t = some v := by
  rw [frame]
  cases h : field s with
  | none => rw [h] at prior; exact False.elim (rejectNil prior)
  | some v => exact ⟨v, rfl⟩

theorem reset : ∃ old new : Option Unit, old ≠ none ∧ new = none :=
  ⟨some (), none, by simp, rfl⟩

#print axioms pass
#print axioms reset
end Chain.FieldGate
