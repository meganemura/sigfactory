namespace Chain.Abrupt

variable {Value Site : Type}

theorem normal (returns : Site → Value → Prop) (skip : Site → Prop)
    (ok : Value → Prop)
    (abrupt : ∀ s v, skip s → ¬ returns s v)
    (checked : ∀ s v, ¬ skip s → returns s v → ok v)
    {s v} (run : returns s v) : ok v :=
  checked s v (fun h => abrupt s v h run) run

-- The raising expression supplies no normal result. Recovery is a
-- different site and still needs its own result check.
inductive SiteKind where
  | call | handler

def returns : SiteKind → Bool → Prop
  | .call, _ => False
  | .handler, v => v = false

theorem handler : (∀ v, ¬ returns .call v) ∧ returns .handler false ∧ false ≠ true :=
  ⟨fun _ h => h, rfl, by decide⟩

#print axioms normal
#print axioms handler
end Chain.Abrupt
