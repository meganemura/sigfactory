import SafeChain
namespace Sigfactory.ComparisonUse
open ControllerRenders FallbackEffects SafeChain

-- From the comparison outwards, conditional on reaching it. A right
-- operand passes its value through. A left operand may trigger a suffix.
inductive Frame where
  | right
  | left (isAnd : Bool) (suffix : Nat → Obs)

def applyFrame (f : Frame) (p : Obs) : Obs :=
  match f, p.exit with
  | .left isAnd next, .returns v =>
    if truthy v == isAnd then
      let q := next p.state
      { q with events := p.events ++ q.events }
    else p
  | _, _ => p

def applyAll (fs : List Frame) (p : Obs) := fs.foldl (fun o f => applyFrame f o) p

def masks : List Frame → Bool
  | [] => false
  | .left false _ :: _ => true
  | _ :: rest => masks rest

def observe (test : Bool) (o : Obs) : Option Bool × Option Outcome × Nat × List Nat :=
  (branch o, if test then none else some o.exit, o.state, o.events)

theorem pair (fs : List Frame) (test : Bool) (s : Nat) (es : List Nat) :
    observe test (applyAll fs ⟨.returns .false_, s, es⟩) =
      observe test (applyAll fs ⟨.returns .nil_, s, es⟩) ↔
      test = true ∨ masks fs = true := by
  induction fs with
  | nil => cases test <;> simp [observe, applyAll, branch, truthy, masks]
  | cons f rest ih =>
    cases f with
    | right => exact ih
    | left isAnd next =>
      cases isAnd with
      | true => exact ih
      | false => simp [applyAll, applyFrame, truthy, masks]

theorem exact (other : Send) (v : Value) (nonNil : v ≠ .nil_) (p : Obs)
    (fs : List Frame) (test : Bool) :
    observe test (applyAll fs (step false (nilComparison other v) p)) =
      observe test (applyAll fs (step true (nilComparison other v) p)) ↔
      p.exit ≠ .returns .nil_ ∨ test = true ∨ masks fs = true := by
  obtain ⟨e,s,es⟩ := p
  cases e with
  | raises => simp [step]
  | returns w =>
    cases w <;> simp [step, nilComparison, nonNil, direct, pair]

#print axioms exact
end Sigfactory.ComparisonUse
