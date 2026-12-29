namespace Chain.Requirements

variable {Arg Message : Type}

-- A shared contract must hold for each actual argument whenever its
-- message is used. The set of names alone does not imply this.
theorem transfer {uses : Arg → Message → Prop} {required : Message → Prop}
    {supports : Arg → Message → Prop}
    (covers : ∀ a m, uses a m → required m)
    (checked : ∀ a m, required m → uses a m → supports a m) :
    ∀ a m, uses a m → supports a m :=
  fun a m h => checked a m (covers a m h) h

-- The least profile for a family is the union of actual requirements.
def profile (uses : Arg → Message → Prop) (m : Message) := ∃ a, uses a m

theorem least (uses : Arg → Message → Prop) (p : Message → Prop) :
    (∀ a m, uses a m → p m) ↔ (∀ m, profile uses m → p m) := by
  constructor
  · rintro h m ⟨a, step⟩
    exact h a m step
  · exact fun h a m step => h m ⟨a, step⟩

-- Both receivers accept the same message, but their result tags differ.
theorem counterexample :
    ∃ (accept : Bool → Unit → Prop) (tag : Bool → Bool),
      (∀ m, accept true m ↔ accept false m) ∧ accept true () ∧ tag true ≠ tag false :=
  ⟨fun _ _ => True, id, fun _ => Iff.rfl, trivial, by decide⟩

#print axioms transfer
#print axioms least
#print axioms counterexample
end Chain.Requirements
