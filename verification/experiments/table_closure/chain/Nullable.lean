namespace Chain.Nullable
variable {Seed Target : Type}

def protects (uses : Target → Seed → Prop) (checked : Seed → Prop) :=
  ∀ possible : Seed → Prop, (∀ s, checked s → ¬ possible s) →
    ∀ t s, uses t s → ¬ possible s

theorem exactChecks (uses : Target → Seed → Prop) (checked : Seed → Prop) :
    protects uses checked ↔ ∀ t s, uses t s → checked s := by
  constructor
  · intro safe t s edge
    apply Classical.byContradiction
    intro missing
    exact safe (fun x => x = s) (fun x hx e => missing (e ▸ hx)) t s edge rfl
  · intro allUsed possible clear t s edge
    exact clear s (allUsed t s edge)

#print axioms exactChecks
end Chain.Nullable
