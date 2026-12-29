import Assignment

namespace Chain.Responses
open Assignment

variable {State Value : Type}

-- A normal status assignment can be surrounded by wrappers. Their
-- effects may differ, but each must preserve the result.
inductive Wrapped (m : Model State Value) : State → State → Value → Prop where
  | direct {s t v} : Eval m s t v → Wrapped m s t v
  | around {s t u v} : Wrapped m s t v → (post : State → State → Prop) →
      post t u → Wrapped m s u v

theorem redirect {m : Model State Value} {integer : Value → Prop} {s t v}
    (status : ∀ a b x, m.prepare s a → m.rhs a b x → integer x)
    (run : Wrapped m s t v) : integer v := by
  induction run with
  | direct h => exact normal status h
  | around _ _ _ ih => exact ih

-- A response effect alone does not determine the last expression.
theorem effect :
    ∃ (send : Bool → Bool → Prop), send true true ∧ send true false :=
  ⟨fun written _ => written = true, rfl, rfl⟩

#print axioms redirect
#print axioms effect
end Chain.Responses
