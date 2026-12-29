namespace Chain.Backflow

variable {Value Use : Type}

-- Only uses reached by this particular execution impose obligations.
def Fits (active : Use → Prop) (need : Use → Value → Prop) (v : Value) :=
  ∀ u, active u → need u v

theorem pull (passes : Use → Value → Prop) (need : Use → Value → Prop)
    (checked : ∀ u v, passes u v → need u v)
    (active : Use → Prop) (v : Value)
    (same : ∀ u, active u → passes u v) : Fits active need v :=
  fun u hu => checked u v (same u hu)

-- Without knowing the branch the bound is a union of per-path
-- intersections. A conjunction of all possible uses is too strong.
theorem branches (a b : Use → Prop) (need : Use → Value → Prop) (v : Value)
    (seen : ∃ active, (active = a ∨ active = b) ∧ Fits active need v) :
    Fits a need v ∨ Fits b need v := by
  obtain ⟨active, ha | hb, h⟩ := seen
  · exact .inl (ha ▸ h)
  · exact .inr (hb ▸ h)

theorem exclusive :
    (∀ v : Bool, Fits (fun u => u = v) (fun u x => u = x) v) ∧
    ¬ (∃ v : Bool, Fits (fun _ => True) (fun u x => u = x) v) := by
  refine ⟨fun _ _ h => h, ?_⟩
  rintro ⟨v, h⟩
  cases (h true trivial).trans (h false trivial).symm

#print axioms pull
#print axioms branches
#print axioms exclusive
end Chain.Backflow
