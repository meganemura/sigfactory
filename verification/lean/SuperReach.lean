import ControllerRenders

namespace Sigfactory.SuperReach
open ControllerRenders

inductive Step where
  | enter | early | raised | unknown
  deriving DecidableEq

abbrev Test := Option Outcome

def branch (test : Test) (yes no : Step) : Step :=
  match test with
  | none => .unknown
  | some .raises => .raised
  | some (.returns v) => if truthy v then yes else no

-- b describes evaluation only in the state after a falsey first call.
def either (a b : Test) := branch a .early (branch b .early .enter)

def unlessRaise (test : Test) (raises : Bool) :=
  branch test .enter (if raises then .raised else .unknown)

def returned (a : Test) (bit : Bool) :=
  ∃ v, a = some (.returns v) ∧ truthy v = bit

theorem eitherExact (a b : Test) :
    either a b = .enter ↔ returned a false ∧ returned b false := by
  cases a with
  | none => simp [either, branch, returned]
  | some x =>
    cases x with
    | raises => simp [either, branch, returned]
    | returns v =>
      cases h : truthy v
      · cases b with
        | none => simp [either, branch, returned, h]
        | some y =>
          cases y <;> simp [either, branch, returned, h]
      · simp [either, branch, returned, h]

theorem unlessExact (a : Test) (raises : Bool) :
    unlessRaise a raises = .enter ↔ returned a true := by
  cases a with
  | none => simp [unlessRaise, branch, returned]
  | some x =>
    cases x <;> cases raises <;> simp [unlessRaise, branch, returned]

def observe (s : Step) (parent : Test) : Test :=
  match s with
  | .enter => parent
  | .early => some (.returns .false_)
  | .raised => some .raises
  | .unknown => none

theorem change (s : Step) (a b : Outcome) :
    observe s (some a) ≠ observe s (some b) ↔ s = .enter ∧ a ≠ b := by
  cases s <;> simp [observe]

-- Two unknowns are never positive evidence of preservation.
theorem known (s : Step) (p : Test) :
    (observe s p).isSome = true ↔ s ≠ .unknown ∧ (s = .enter → p.isSome = true) := by
  cases s <;> simp [observe]

#print axioms eitherExact
#print axioms unlessExact
#print axioms change
#print axioms known
end Sigfactory.SuperReach

namespace Sigfactory.SuperReach
open ControllerRenders

def compare (s : Step) (a b : Test) : Option Bool := do
  let old ← observe s a
  let fresh ← observe s b
  return decide (old ≠ fresh)

theorem masked (s : Step) (a b : Test) :
    compare s a b = some false ↔
      s = .early ∨ s = .raised ∨ (s = .enter ∧ ∃ v, a = some v ∧ b = some v) := by
  cases s <;> cases a <;> cases b <;> simp [compare, observe]
  exact eq_comm

#print axioms masked
end Sigfactory.SuperReach
