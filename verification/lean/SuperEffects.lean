import SuperOrWrite
namespace Sigfactory.SuperEffects
open ControllerRenders SuperOrWrite

structure State where
  first : Value
  field : Option Value
  frozen : Bool
  deriving DecidableEq

inductive Step where
  | put (v : Value)
  | freeze
  | fail

inductive Exit where
  | frozen | raised | sent (xs : List Value)
  deriving DecidableEq

def rhs (s : State) (value arg : Value) : List Step → State × Exit
  | [] => if s.frozen then (s, .frozen) else
      ({s with field := some value}, .sent (sendPacket s.first value arg))
  | .fail :: _ => (s, .raised)
  | .freeze :: rest => rhs {s with frozen := true} value arg rest
  | .put v :: rest => if s.frozen then (s, .frozen)
      else rhs {s with first := v} value arg rest

def execute (s : State) (value arg : Value) (steps : List Step) :=
  if truthy (s.field.getD .nil_) then (s, Exit.sent (sendPacket s.first (s.field.getD .nil_) arg))
  else rhs s value arg steps

theorem residual (s value arg steps) :
    let out := rhs s value arg steps
    match out.2 with
    | .sent xs => out.1.field = some value ∧ xs = [out.1.first, value, arg]
    | _ => out.1.field = s.field := by
  induction steps generalizing s with
  | nil => cases h : s.frozen <;> simp [rhs,h,packetDef]
  | cons op rest ih =>
    cases op with
    | fail => simp [rhs]
    | freeze => exact ih {s with frozen := true}
    | put v =>
      cases h : s.frozen with
      | true => simp [rhs,h]
      | false => simpa only [rhs,h,Bool.false_eq_true, ite_eq_right, not_false_eq_true] using ih {s with first := v}

theorem edit (s : State) (value arg a b : Value) (rest : List Step)
    (openState : s.frozen = false) (active : truthy (s.field.getD .nil_) = false)
    (stop : rest = [.fail] ∨ rest = [.freeze]) :
    (execute s value arg (.put a :: rest)).2 = (execute s value arg (.put b :: rest)).2 ∧
    (execute s value arg (.put a :: rest) = execute s value arg (.put b :: rest) ↔ a = b) := by
  rcases stop with rfl | rfl <;> simp [execute, active, rhs, openState]

#print axioms residual
#print axioms edit
end Sigfactory.SuperEffects
