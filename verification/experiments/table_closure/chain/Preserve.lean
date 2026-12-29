namespace Chain.Preserve

variable {Value : Type}

-- A block escape can replace the result of the whole send.
inductive Outcome (Value : Type) where
  | normal
  | escape (value : Value)

def result (receiver : Value) : Outcome Value → Value
  | .normal => receiver
  | .escape v => v

theorem exact (ok : Value → Prop) (receiver : Value) (possible : Outcome Value → Prop) :
    (∀ o, possible o → ok (result receiver o)) ↔
      (possible .normal → ok receiver) ∧ (∀ v, possible (.escape v) → ok v) := by
  constructor
  · intro h
    exact ⟨h .normal, fun v => h (.escape v)⟩
  · intro h o
    cases o with
    | normal => exact h.1
    | escape v => exact h.2 v

theorem counterexample : result true (.escape false) ≠ true := by decide
#print axioms exact
#print axioms counterexample
end Chain.Preserve
