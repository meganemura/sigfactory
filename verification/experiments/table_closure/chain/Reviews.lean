namespace Chain.Reviews

variable {Site Impl Value : Type}

-- The local proof establishes dispatch and argument conditions. The
-- implementation proof is quantified over all such calls.
theorem share (runs : Site → Value → Prop) (lookup : Site → Impl → Prop)
    (pre : Site → Impl → Prop) (exec : Site → Impl → Value → Prop)
    (ok : Value → Prop)
    (localProof : ∀ s v, runs s v → ∃ i, lookup s i ∧ pre s i ∧ exec s i v)
    (library : ∀ i s v, lookup s i → pre s i → exec s i v → ok v) :
    ∀ s v, runs s v → ok v := by
  intro s v h
  obtain ⟨i, l, p, e⟩ := localProof s v h
  exact library i s v l p e

def choose (first second : Option Value) (fallback : Value) : Value :=
  first.getD (second.getD fallback)

theorem fixed (fallback : Value) : choose none none fallback = fallback := rfl

theorem priority : choose (some false) (some true) true ≠ true := by decide

#print axioms share
#print axioms fixed
#print axioms priority
end Chain.Reviews
