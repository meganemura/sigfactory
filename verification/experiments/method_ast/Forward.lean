import Super

namespace Forward
open Lookup

-- IDs refer to fixed definitions. Values are opaque positional tokens.
inductive Action where
  | finish
  | forward
  | explicitArgs (indices : List Nat)
  deriving DecidableEq

structure Frame where
  arity : Nat
  action : Action

inductive Outcome where
  | returned (values : List Nat)
  | arityError (expected supplied : Nat)
  | missing
  | invalidIndex
  deriving DecidableEq

def selectArgs (args : List Nat) (indices : List Nat) :=
  indices.mapM fun i => args[i]?

variable (code : Nat → Frame)

def step (frame : Frame) (args : List Nat) (next : List Nat → Outcome) : Outcome :=
  if args.length != frame.arity then .arityError frame.arity args.length
  else match frame.action with
    | .finish => .returned args
    | .forward => next args
    | .explicitArgs indices =>
      match selectArgs args indices with
      | some values => next values
      | none => .invalidIndex

def run : List Slot → List Nat → Outcome
  | [], _ | .blocked :: _, _ => .missing
  | .miss :: rest, args => run rest args
  | .body id :: rest, args => step (code id) args (run rest)

-- Relate the argument evaluator to the existing position certificate.
theorem at_target (chain : List Slot) (i id : Nat) (args : List Nat)
    (ok : accepts chain i id = true) :
    run code chain args = step (code id) args (run code (chain.drop (i+1))) := by
  induction chain generalizing i with
  | nil => cases i <;> contradiction
  | cons s rest ih =>
    cases s <;> cases i <;> simp [accepts] at ok
    · exact ih _ ok
    · subst id
      rfl

theorem arity_error (chain : List Slot) (i id : Nat) (args : List Nat)
    (ok : accepts chain i id = true) (bad : args.length ≠ (code id).arity) :
    run code chain args = .arityError (code id).arity args.length := by
  rw [at_target code chain i id args ok]
  simp [step, bad]

theorem bare (n : Nat) (args : List Nat) (next : List Nat → Outcome)
    (ok : args.length = n) : step ⟨n, .forward⟩ args next = next args := by
  simp [step, ok]

theorem empty (n : Nat) (args : List Nat) (next : List Nat → Outcome)
    (ok : args.length = n) : step ⟨n, .explicitArgs []⟩ args next = next [] := by
  simp [step, ok, selectArgs]

def continues (id : Nat) := (code id).action != .finish

theorem sufficient (chain : List Slot) :
    run code (SuperLookup.reads (continues code) chain) = run code chain := by
  induction chain with
  | nil => rfl
  | cons s rest ih =>
    cases s with
    | miss => exact ih
    | blocked => rfl
    | body id =>
      funext args
      cases h : (code id).action <;>
        simp [SuperLookup.reads, continues, h, run, ih, step]

def reuse (old fresh : List Slot) (before after : List Nat) :=
  SuperLookup.reuse (continues code) old fresh && before == after

theorem preserved {old fresh : List Slot} {before after : List Nat}
    (hit : reuse code old fresh before after = true) :
    run code old before = run code fresh after := by
  simp [reuse, SuperLookup.reuse] at hit
  rw [← sufficient code old, ← sufficient code fresh, hit.1.2, hit.2]

theorem invalidate {old fresh : List Slot} {before after : List Nat}
    (changed : run code old before ≠ run code fresh after) :
    reuse code old fresh before after = false := by
  cases h : reuse code old fresh before after with
  | false => rfl
  | true => exact False.elim (changed (preserved code h))

def update (old fresh : List Slot) (before after : List Nat) :=
  if reuse code old fresh before after then run code old before else run code fresh after

theorem update_eq (old fresh : List Slot) (before after : List Nat) :
    update code old fresh before after = run code fresh after := by
  unfold update
  split
  · next hit => exact preserved code hit
  · rfl

#print axioms update_eq
#print axioms at_target
#print axioms arity_error
#print axioms invalidate
end Forward
