import ExecutedSuper
namespace Sigfactory.CallerDecision
open Lookup SuperResult ControllerRenders

-- Only the branch chosen by a caller. Unknown is not false.
def decision (body : Nat → Body) (env : Env) : List Slot → Option Bool
  | [] | .blocked :: _ => none
  | .miss :: xs => decision body env xs
  | .body id :: xs =>
    match body id with
    | .terminal k => some (truthy (env k))
    | .delegate => decision body env xs
    | .fallback k =>
      if truthy (env k) then some true else decision body env xs

theorem projects (body env xs) :
    decision body env xs = (run body env xs).map (fun t => truthy t.1) := by
  induction xs with
  | nil => rfl
  | cons s xs ih =>
    cases s with
    | blocked => rfl
    | miss => exact ih
    | body id =>
      cases h : body id with
      | fallback k =>
        cases e : run body env xs <;> cases g : truthy (env k) <;>
          simp [decision, run, h, g, ih, e]
      | _ => simp [decision, run, h, ih]

def same (a b : Option Bool) := a.isSome && a == b

theorem exact (body env xs body' env' ys) :
    same (decision body env xs) (decision body' env' ys) = true ↔
      ∃ a b, run body env xs = some a ∧ run body' env' ys = some b ∧
        truthy a.1 = truthy b.1 := by
  rw [projects, projects]
  cases run body env xs <;> cases run body' env' ys <;> simp [same]

example : same none none = false := rfl
#print axioms exact
end Sigfactory.CallerDecision
