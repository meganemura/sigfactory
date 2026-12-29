namespace Chain.Binding

variable {Value : Type}

-- The outer option records presence. A supplied Ruby nil is a value.
inductive Bound (fallback : Value → Prop) : Option Value → Value → Prop where
  | supplied (v) : Bound fallback (some v) v
  | omitted {v} : fallback v → Bound fallback none v

theorem exactInputs (calls : Option Value → Prop) (fallback ok : Value → Prop) :
    (∀ a v, calls a → Bound fallback a v → ok v) ↔
    (∀ v, calls (some v) → ok v) ∧ (calls none → ∀ v, fallback v → ok v) := by
  constructor
  · intro h
    exact ⟨fun v hv => h _ _ hv (.supplied v), fun ha v hv => h _ _ ha (.omitted hv)⟩
  · rintro ⟨actual, defaultCase⟩ a v ha bind
    cases bind with
    | supplied v => exact actual v ha
    | omitted hv => exact defaultCase ha _ hv

theorem forward (calls : Option Value → Prop) (fallback ok : Value → Prop)
    (actual : ∀ v, calls (some v) → ok v)
    (defaultCase : calls none → ∀ v, fallback v → ok v)
    (received : Value → Prop)
    (cover : ∀ v, received v → ∃ a, calls a ∧ Bound fallback a v) :
    ∀ v, received v → ok v := by
  intro v hv
  obtain ⟨a, ha, h⟩ := cover v hv
  exact (exactInputs calls fallback ok).mpr ⟨actual, defaultCase⟩ a v ha h

theorem explicitNil :
    Bound (fun v : Option Nat => v = some 1) (some none) none ∧
    ¬ Bound (fun v : Option Nat => v = some 1) none none := by
  refine ⟨.supplied _, ?_⟩
  intro h
  cases h with
  | omitted eq => cases eq

#print axioms exactInputs
#print axioms forward
#print axioms explicitNil
end Chain.Binding
