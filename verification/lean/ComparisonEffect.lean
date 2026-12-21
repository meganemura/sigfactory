import ComparisonUse
namespace Sigfactory.ComparisonEffect
open ControllerRenders FallbackEffects ComparisonUse SafeChain

-- Start on the reached nil receiver path. rhs records the resulting
-- state and events since the end of receiver evaluation.
def ordinary (rhs : Obs) : Obs :=
  match rhs.exit with
  | .raises => rhs
  | .returns v => { rhs with exit := .returns (if v = .nil_ then .other 1 else .false_) }

theorem testExact (rhs : Obs) (s : Nat) :
    observe true (ordinary rhs) = observe true (direct .nil_ s) ↔
      (∃ v, rhs.exit = .returns v ∧ v ≠ .nil_) ∧ rhs.state = s ∧ rhs.events = [] := by
  obtain ⟨e, st, es⟩ := rhs
  cases e with
  | raises => simp [ordinary, observe, branch, direct]
  | returns v => cases v <;> simp [ordinary, observe, branch, direct, truthy]

theorem valueDiff (rhs : Obs) (s : Nat) :
    observe false (ordinary rhs) ≠ observe false (direct .nil_ s) := by
  obtain ⟨e, st, es⟩ := rhs
  cases e with
  | raises => simp [ordinary, observe, direct]
  | returns v => cases v <;> simp [ordinary, observe, direct]

theorem andExact (rhs : Obs) (s : Nat) (next : Nat → Obs) :
    applyFrame (.left true next) (ordinary rhs) = direct .nil_ s ↔
      rhs.exit = .returns .nil_ ∧ rhs.events = [] ∧ next rhs.state = direct .nil_ s := by
  obtain ⟨e, st, es⟩ := rhs
  cases e with
  | raises => simp [ordinary, applyFrame, direct]
  | returns v =>
    cases h : next st with
    | mk out state events =>
      cases v <;> simp [ordinary, applyFrame, direct, truthy, h, and_assoc, and_comm, and_left_comm]

#print axioms testExact
#print axioms valueDiff
#print axioms andExact
end Sigfactory.ComparisonEffect
