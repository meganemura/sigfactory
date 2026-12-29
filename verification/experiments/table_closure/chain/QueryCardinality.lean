namespace Chain.QueryCardinality

inductive Shape where
  | scalar
  | emptyArray
  | otherArray

inductive Result (V : Type) where
  | record : V → Result V
  | batch : List V → Result V

variable {V : Type}

-- Normal outcomes only. Array keys may be composite identifiers.
inductive Find (model : V → Prop) : Shape → Result V → Prop where
  | one {v} : model v → Find model .scalar (.record v)
  | empty : Find model .emptyArray (.batch [])
  | composite {v} : model v → Find model .otherArray (.record v)
  | many {vs} : (∀ v ∈ vs, model v) → Find model .otherArray (.batch vs)

theorem scalarBound (model : V → Prop) {out} (h : Find model .scalar out) :
    ∃ v, out = .record v ∧ model v := by
  cases h with
  | one hv => exact ⟨_, rfl, hv⟩

theorem missingShape (model : V → Prop) :
    ¬ (∀ s out, Find model s out → ∃ v, out = .record v) := by
  intro h
  obtain ⟨_, impossible⟩ := h _ _ .empty
  contradiction

#print axioms scalarBound
#print axioms missingShape

-- Path parameters overwrite earlier request entries. The same key must
-- survive to the call, and an earlier disjunct can bypass it.
def merged (input : Shape) (path : Option Shape) : Shape :=
  path.getD input

theorem memberBound (model : V → Prop) (input : Shape) {out}
    (h : Find model (merged input (some .scalar)) out) :
    ∃ v, out = .record v ∧ model v :=
  scalarBound model h

theorem fallbackBypass :
    (some Shape.emptyArray).getD (merged .scalar (some .scalar)) = .emptyArray :=
  rfl

#print axioms memberBound
#print axioms fallbackBypass
end Chain.QueryCardinality
