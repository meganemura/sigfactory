import DelegateEquality
namespace Sigfactory.DelegateError
open ControllerRenders DelegateEquality BareRaise

variable {E : Type}

-- First field records whether the right equality method was entered.
def guard (probe : Sum E Bool) (reply : Sum E Value) : Bool × Sum E Bool :=
  match probe with
  | .inl e => (false, .inl e)
  | .inr false => (false, .inr false)
  | .inr true => (true, reply.map id (fun v => answer (.foreign true v)))

def run (caught : E) (probe : Sum E Bool) (reply : Sum E Value) :=
  handle caught caught none (guard probe reply) ()

theorem replaced (caught err : E) (probe : Sum E Bool) (reply : Sum E Value)
    (fresh : err ≠ caught) :
    (run caught probe reply).2 = .inl err ↔
      probe = .inl err ∨ (probe = .inr true ∧ reply = .inl err) := by
  rcases probe with e | b
  · simp [run, guard, handle]
  cases b
  · simp [run, guard, handle]
  rcases reply with e | v
  · simp [run, guard, handle]
  cases h : truthy v <;> simp [run, guard, handle, answer, h, bare, EnsureContext.current, Ne.symm fresh]

theorem masked (caught : E) (probe : Sum E Bool) (x y : Sum E Value)
    (skip : probe ≠ .inr true) :
    run caught probe x = run caught probe y := by
  rcases probe with e | b
  · rfl
  cases b <;> simp_all [run, guard]

#print axioms replaced
#print axioms masked
end Sigfactory.DelegateError
