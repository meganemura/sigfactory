namespace Chain.Family

variable {Site Value Tag : Type}

-- Pull each local condition back through a shared tag, not through a
-- shared value. The continuations may differ at every site.
theorem intersect (run : Site → Value → Prop) (tag : Value → Tag)
    (allowed : Site → Tag → Prop) (common : Tag)
    (uniform : ∀ i v, run i v → tag v = common)
    (live : ∀ i, ∃ v, run i v)
    (localCheck : ∀ i v, run i v → allowed i (tag v)) :
    ∀ i, allowed i common := by
  intro i
  obtain ⟨v, hv⟩ := live i
  rw [← uniform i v hv]
  exact localCheck i v hv

theorem transfer (run : Site → Value → Prop) (tag : Value → Tag)
    (allowed : Site → Tag → Prop) (common : Tag)
    (uniform : ∀ i v, run i v → tag v = common)
    (checked : ∀ i, allowed i common)
    (send : Site → Value → Value → Prop) (ok : Site → Value → Prop)
    (contract : ∀ i v w, allowed i (tag v) → send i v w → ok i w) :
    ∀ i v w, run i v → send i v w → ok i w := by
  intro i v w hv h
  apply contract i v w _ h
  rw [uniform i v hv]
  exact checked i

theorem varying :
    (∀ i : Bool, ∃ v : Bool, i = v) ∧ ¬ (∃ v : Bool, ∀ i : Bool, i = v) := by
  refine ⟨fun i => ⟨i, rfl⟩, ?_⟩
  rintro ⟨v, h⟩
  cases (h false).trans (h true).symm

-- A single-target family costs one unit. Dropping it loses at
-- most one release, so the remaining structural cost cannot rise.
theorem dropSingle (total before after charge : Nat)
    (lost : before ≤ after + 1) (bounded : before ≤ total) :
    total - after + charge ≤ total - before + (charge + 1) := by omega

#print axioms intersect
#print axioms transfer
#print axioms varying
#print axioms dropSingle
end Chain.Family
