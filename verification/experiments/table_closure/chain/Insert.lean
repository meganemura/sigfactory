namespace Chain.Insert
variable {V : Type}

def covers (label : V → Prop) (inputs : V → Prop) := ∀ v, inputs v → label v

theorem addInputs (old extra label : V → Prop) (prior : covers label old) :
    covers label (fun x => old x ∨ extra x) ↔ covers label extra := by
  constructor
  · exact fun h x hx => h x (.inr hx)
  · intro h x hx
    exact hx.elim (prior x) (h x)

theorem requirement {S T : Type} (needs : T → S → Prop)
    (ready : T → Prop) (known : S → Prop)
    (allInputs : ∀ t, ready t → ∀ s, needs t s → known s)
    (s : S) (witness : ∃ t, ready t ∧ needs t s) : known s := by
  obtain ⟨t, h, e⟩ := witness
  exact allInputs t h s e

#print axioms addInputs
#print axioms requirement
end Chain.Insert
