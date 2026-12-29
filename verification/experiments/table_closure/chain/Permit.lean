namespace Chain.Permit

variable {Value State : Type}

inductive Exit where | direct | selfSend

-- Only normal results are modeled. The first relation includes allocation.
-- The second covers filtering and all intervening state changes.
structure Model (Value State : Type) where
  make : State → State → Value → Prop
  filter : Value → State → State → Prop
  finish : Value → State → State → Value → Prop

inductive Run (m : Model Value State) : Exit → State → State → Value → Prop where
  | direct {s a b v} : m.make s a v → m.filter v a b → Run m .direct s b v
  | send {s a b c v w} : m.make s a v → m.filter v a b → m.finish v b c w →
      Run m .selfSend s c w

theorem normal {m : Model Value State} {ok : Value → Prop} {exit s u v}
    (made : ∀ i j x, m.make i j x → ok x)
    (identity : exit = .selfSend → ∀ x i j y, m.finish x i j y → y = x)
    (run : Run m exit s u v) : ok v := by
  cases run with
  | direct h _ => exact made _ _ _ h
  | send h _ f =>
    rw [identity rfl _ _ _ _ f]
    exact made _ _ _ h

-- A non-parameter value can pass the inner check. What matters is
-- whether the outer call can return normally on an uncovered receiver.
theorem outer {m : Model Value State} {ok : Value → Prop} {exit : Exit}
    (inner : Value → Prop) (send : Value → State → State → Value → Prop)
    (made : ∀ i j x, m.make i j x → ok x)
    (identity : exit = .selfSend → ∀ x i j y, m.finish x i j y → y = x)
    (covers : ∀ r s u v, inner r → send r s u v → Run m exit s u v)
    {r s u v} (h : inner r) (step : send r s u v) : ok v :=
  normal made identity (covers _ _ _ _ h step)

theorem split {Receiver : Type} (eligible handles : Receiver → Prop)
    (send : Receiver → Value → Prop) (ok : Value → Prop)
    (onEntry : ∀ r v, eligible r → handles r → send r v → ok v)
    (missing : ∀ r v, eligible r → ¬ handles r → ¬ send r v)
    {r v} (e : eligible r) (step : send r v) : ok v := by
  by_cases h : handles r
  · exact onEntry r v e h step
  · exact False.elim (missing r v e h step)

#print axioms split
namespace Shop
inductive Item where | params | flag
open Item

def model : Model Item Unit where
  make _ _ x := x = params
  filter _ _ _ := True
  finish x _ _ y := y = x

def inner (_ : Item) := True
def send (r : Item) (_ _ : Unit) (v : Item) := r = params ∧ v = params

theorem witness :
    inner flag ∧ flag ≠ params ∧ send params () () params ∧
    (∀ r v, inner r → send r () () v → v = params) := by
  refine And.intro trivial (And.intro (by intro h; cases h) (And.intro ⟨rfl, rfl⟩ ?_))
  intro r v h step
  apply outer (m := model) (exit := .selfSend) inner send
    (fun _ _ _ mk => mk) (fun _ _ _ _ _ f => f) _ h step
  intro x s u y _ returned
  rw [returned.2]
  exact .send (a := ()) (b := ()) (v := params) rfl trivial rfl
end Shop
#print axioms Shop.witness
#print axioms normal
#print axioms outer
end Chain.Permit
