import PartialSuper
import ExecutedSuper

namespace Sigfactory.GuardedSuper
open SuperResult PartialSuper LookupPair PartialLookup ControllerRenders

-- The forwarded argument is a read-only entry in the environment.
-- A reached unknown blocks the observation. A skipped one need not.
theorem completed (body env xs ys t) (fit : Fits xs ys)
    (done : run body env (pessimistic xs) = some t) :
    run body env ys = some t := by
  induction fit generalizing t with
  | nil => exact done
  | hole => contradiction
  | known s _ ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih _ done
    | body i =>
      cases h : body i with
      | terminal k => simpa [pessimistic, run, h] using done
      | delegate =>
        simp [run, h]
        apply ih
        simpa [pessimistic, run, h] using done
      | fallback k =>
        cases c : truthy (env k) with
        | true => simpa [pessimistic, run, h, c] using done
        | false =>
          simp [pessimistic, run, h, c, Option.map_eq_some_iff] at done
          obtain ⟨u, ks, hu, rfl⟩ := done
          simp [run, h, c, ih _ hu]

variable {A : Type} [DecidableEq A]

def diff (observe : Value → A) (a b : Option Trace) : Option Bool := do
  let x ← a
  let y ← b
  return decide (observe x.1 ≠ observe y.1)

theorem exactDiff (observe : Value → A) (f g : Nat → Body) (e d : Env)
    (a b : Path) (flag : Bool) :
    diff observe (run f e (pessimistic a)) (run g d (pessimistic b)) = some flag ↔
    ∀ x y, Fits a x → Fits b y →
      diff observe (run f e x) (run g d y) = some flag := by
  constructor
  · intro h x y hx hy
    cases l : run f e (pessimistic a) <;> cases r : run g d (pessimistic b) <;>
      rw [l, r] at h <;> try contradiction
    rw [completed _ _ _ _ _ hx l, completed _ _ _ _ _ hy r]
    exact h
  · exact fun h => h _ _ (fits a) (fits b)

#print axioms exactDiff
end Sigfactory.GuardedSuper

namespace Sigfactory.GuardedSuper
open SuperResult ControllerRenders

def wrapper : Nat → Body
  | 0 => .fallback 0
  | n => .terminal n

def inputs (arg : Value) : Env
  | 0 => arg
  | 1 => .string 1
  | _ => .string 2

def result (arg : Value) (parent : Nat) :=
  run wrapper (inputs arg) [.body 0, .body parent]

theorem changedInputs (arg : Value) :
    diff id (result arg 1) (result arg 2) = some (!truthy arg) ∧
    diff truthy (result arg 1) (result arg 2) = some false := by
  cases arg <;> simp [diff, result, run, wrapper, inputs, truthy]

#print axioms changedInputs
end Sigfactory.GuardedSuper
