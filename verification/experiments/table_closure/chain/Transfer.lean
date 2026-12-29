import Arrays
import Locals

namespace Chain.Transfer

open Locals

variable {Name Value State : Type}

-- A covered invocation receives the value of a stable local. The producer
-- and consumer contracts apply only to normal results of resolved calls.
theorem argument
    (produce : State → State → Value → Prop)
    (consume : Value → State → State → Value → Prop)
    (shape ok : Value → Prop)
    (producer : ∀ s u v, produce s u v → shape v)
    (consumer : ∀ x u w v, shape x → consume x u w v → ok v)
    (step : Env Name Value → Env Name Value → Prop) (name : Name)
    (preserve : ∀ s t, step s t → t name = s name)
    (received : Value → Prop)
    (coverage : ∀ v, received v → ∃ initial read s u w x,
      produce s u x ∧ consume x u w (initial name) ∧
      Trace step initial read ∧ read name = v) :
    ∀ v, received v → ok v := by
  intro v hv
  obtain ⟨initial, read, s, u, w, x, hp, hc, path, rfl⟩ := coverage v hv
  have start : ok (initial name) :=
    Arrays.consume produce consume shape ok producer consumer
      (s := s) (w := w) ⟨u, x, hp, hc⟩
  exact forward ⟨initial, start, path⟩ preserve

-- One good route cannot constrain a second, uncovered caller.
theorem otherCaller (seen : Bool → Prop) (good : seen true) (extra : seen false) :
    (∃ v, seen v ∧ v = true) ∧ ¬ (∀ v, seen v → v = true) :=
  ⟨⟨true, good, rfl⟩, fun all => by cases all false extra⟩

#print axioms argument
#print axioms otherCaller
end Chain.Transfer
