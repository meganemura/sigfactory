namespace Chain.Ordinary
variable {Slot Label : Type}

theorem forced (decided derivable : Slot → Prop)
    (complete : ∀ s, decided s ∨ derivable s) (s : Slot)
    (blocked : ¬ derivable s) : decided s :=
  (complete s).resolve_right blocked

inductive Route (edge : Slot → Slot → Prop) (seed : Slot → Label → Prop) :
    Slot → Label → Prop where
  | initial {s v} : seed s v → Route edge seed s v
  | follow {s t v} : Route edge seed s v → edge s t → Route edge seed t v

theorem transfer {edge : Slot → Slot → Prop} {seed ok : Slot → Label → Prop}
    (initial : ∀ s v, seed s v → ok s v)
    (moves : ∀ s t v, edge s t → ok s v → ok t v)
    {x v} (path : Route edge seed x v) : ok x v := by
  induction path with
  | initial h => exact initial _ _ h
  | follow _ h ih => exact moves _ _ _ h ih

#print axioms forced
#print axioms transfer
end Chain.Ordinary
