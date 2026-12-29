namespace Chain.Reach

variable {Slot : Type}

-- A fixed graph of inference rules. A blocked slot can only be seeded.
structure Rules (Slot : Type) where
  enabled : Slot → Prop
  input : Slot → Slot → Prop

inductive Known (g : Rules Slot) (seed : Slot → Prop) : Slot → Prop where
  | given {x} : seed x → Known g seed x
  | rule {x} : g.enabled x →
      (∀ y, g.input x y → Known g seed y) → Known g seed x

def Base (g : Rules Slot) := Known g (fun _ => False)

inductive Route (g : Rules Slot) (seed : Slot → Prop) : Slot → Prop where
  | start {x} : seed x → ¬ Base g x → Route g seed x
  | step {x y} : Route g seed y → g.input x y → ¬ Base g x → Route g seed x

theorem upper {g : Rules Slot} {seed : Slot → Prop} {x}
    (known : Known g seed x) (fresh : ¬ Base g x) : Route g seed x := by
  induction known with
  | given h => exact .start h fresh
  | @rule x active _ ih =>
    apply Classical.byContradiction
    intro no
    apply fresh
    apply Known.rule active
    intro y edge
    apply Classical.byContradiction
    intro h
    exact no (.step (ih y edge h) edge fresh)

theorem incoming {g : Rules Slot} {seed : Slot → Prop} {x}
    (known : Known g seed x) (fresh : ¬ Base g x) (notSeed : ¬ seed x) :
    ∃ y, g.input x y ∧ ¬ Base g y := by
  cases upper known fresh with
  | start h _ => exact False.elim (notSeed h)
  | @step _ y r e _ =>
    refine ⟨y, e, ?_⟩
    cases r with
    | start _ h => exact h
    | step _ _ h => exact h

#print axioms upper
#print axioms incoming
end Chain.Reach
