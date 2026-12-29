namespace Chain.Trade

variable {Slot Label : Type}

inductive Proof (rule : Slot → Label → Prop)
    (needs : Slot → Label → Slot → Label → Prop)
    (givenLabel : Slot → Label → Prop) : Slot → Label → Prop where
  | given {s t} : givenLabel s t → Proof rule needs givenLabel s t
  | derive {s t} : rule s t →
      (∀ i v, needs s t i v → Proof rule needs givenLabel i v) →
      Proof rule needs givenLabel s t

-- A substitution must preserve both the slot and the label. No
-- cyclic promise suffices in place of a finite replacement proof.
theorem replace {rule : Slot → Label → Prop}
    {needs : Slot → Label → Slot → Label → Prop}
    {old new : Slot → Label → Prop}
    (supply : ∀ i v, old i v → Proof rule needs new i v)
    {s t} (p : Proof rule needs old s t) : Proof rule needs new s t := by
  induction p with
  | given h => exact supply _ _ h
  | derive h _ ih => exact .derive h ih

-- Equal pending shared fees and decision counts allow a more expensive
-- partial plan to be dropped for any common continuation.
theorem prune (cheap dear extra fee : Nat) (h : cheap ≤ dear) :
    cheap + extra + fee ≤ dear + extra + fee :=
  Nat.add_le_add_right (Nat.add_le_add_right h extra) fee

#print axioms replace
#print axioms prune
end Chain.Trade
