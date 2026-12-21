import GuardedSuper
namespace Sigfactory.SuperLeft
open ControllerRenders SuperResult PartialSuper PartialLookup

-- Boolean records whether the right operand ran. Missing evidence is
-- distinct from a known nil and from a modeled exception.
def finish (left : Value) (right : Option Value) : Option (Value × Bool) :=
  if truthy left then some (left, false) else right.map fun v => (v, true)

theorem observed (l r : Value) :
    finish l (some r) = some (ControllerRenders.orElse l r, !truthy l) := by
  cases h : truthy l <;> simp [finish, ControllerRenders.orElse, h]

theorem needed (l : Value) (r : Option Value) :
    (finish l r).isSome = true ↔ truthy l = true ∨ r.isSome = true := by
  cases r <;> cases h : truthy l <;> simp [finish, h]

theorem preserved (a b x y : Value) :
    finish a (some x) = finish b (some y) ↔
      truthy a = truthy b ∧ (if truthy a then a = b else x = y) := by
  cases ha : truthy a <;> cases hb : truthy b <;> simp [finish, ha, hb]

def runLeft (body env chain right) :=
  (run body env chain).bind fun t => finish t.1 right

theorem completed (body env xs ys right out)
    (fit : Fits xs ys)
    (ok : runLeft body env (pessimistic xs) right = some out) :
    runLeft body env ys right = some out := by
  unfold runLeft at *
  cases h : run body env (pessimistic xs) with
  | none => simp [h] at ok
  | some t =>
    rw [GuardedSuper.completed _ _ _ _ _ fit h]
    rw [h] at ok
    exact ok

#print axioms preserved
#print axioms completed
end Sigfactory.SuperLeft
