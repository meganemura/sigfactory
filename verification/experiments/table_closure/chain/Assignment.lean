namespace Chain.Assignment

variable {State Value : Type}

-- Preparation evaluates the receiver and any index expressions.
-- Only ordinary completion of all three phases is represented.
structure Model (State Value : Type) where
  prepare : State → State → Prop
  rhs : State → State → Value → Prop
  writer : Value → State → State → Value → Prop

inductive Eval (m : Model State Value) : State → State → Value → Prop where
  | write {s a b c v ignored} :
      m.prepare s a → m.rhs a b v → m.writer v b c ignored → Eval m s c v

theorem normal {m : Model State Value} {ok : Value → Prop} {s c v}
    (valid : ∀ a b x, m.prepare s a → m.rhs a b x → ok x)
    (run : Eval m s c v) : ok v := by
  cases run with
  | write pre value _ => exact valid _ _ _ pre value

-- Even a perfectly known writer result does not constrain the RHS.
namespace Shop
def model : Model Unit Bool :=
  ⟨fun _ _ => True, fun _ _ v => v = true, fun _ _ _ v => v = false⟩

theorem witness : Eval model () () true ∧
    (∀ x a b v, model.writer x a b v → v = false) ∧ ¬ Eval model () () false := by
  refine ⟨.write (a := ()) (b := ()) (ignored := false) trivial rfl rfl, ?_, ?_⟩
  · exact fun _ _ _ _ h => h
  · intro h
    have impossible : false = true := normal (ok := fun v => v = true) (fun _ _ _ _ e => e) h
    cases impossible
end Shop
#print axioms normal
#print axioms Shop.witness
end Chain.Assignment
