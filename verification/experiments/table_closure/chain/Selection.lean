namespace Chain.Selection

variable {Slot : Type}

inductive Any (input : Slot → Slot → Prop) (seed : Slot → Prop) : Slot → Prop where
  | start {x} : seed x → Any input seed x
  | step {x y} : input x y → Any input seed y → Any input seed x

inductive Every (input : Slot → Slot → Prop) (seed : Slot → Prop) : Slot → Prop where
  | start {x} : seed x → Every input seed x
  | step {x} : (∃ y, input x y) →
      (∀ y, input x y → Every input seed y) → Every input seed x

variable {input : Slot → Slot → Prop} {seed : Slot → Prop}

theorem relax {x} (h : Every input seed x) : Any input seed x := by
  induction h with
  | start s => exact .start s
  | step existsInput _ ih =>
    obtain ⟨y, edge⟩ := existsInput
    exact .step edge (ih y edge)

-- Single-source sets suffice to compute closure for the relaxed rule.
theorem single {x} : Any input seed x ↔
    ∃ y, seed y ∧ Any input (fun z => z = y) x := by
  constructor
  · intro h
    induction h with
    | start s => exact ⟨_, s, .start rfl⟩
    | step edge _ ih =>
      obtain ⟨y, s, path⟩ := ih
      exact ⟨y, s, .step edge path⟩
  · rintro ⟨y, s, path⟩
    induction path with
    | start eq => exact eq.symm ▸ s |> Any.start
    | step edge _ ih => exact .step edge ih

-- A matched target cannot follow unless its required leaf was seeded.
theorem leaf {x y} (known : Every input seed x) (fresh : ¬ seed x)
    (required : input x y) (terminal : ∀ z, ¬ input y z) : seed y := by
  cases known with
  | start s => exact False.elim (fresh s)
  | step _ all =>
    cases all y required with
    | start s => exact s
    | step someInput _ =>
      obtain ⟨z, h⟩ := someInput
      exact False.elim (terminal z h)

#print axioms leaf
#print axioms relax
#print axioms single
end Chain.Selection
