import SafeArgument
namespace Sigfactory.SafeChain
open ControllerRenders FallbackEffects

-- A send summary includes argument evaluation and dispatch on the
-- given receiver. A raised prefix has no receiver for the next call.
abbrev Send := Value → Nat → Obs

def step (safe : Bool) (send : Send) (p : Obs) : Obs :=
  match p.exit with
  | .raises => p
  | .returns v =>
    if safe && v == .nil_ then p
    else
      let q := send v p.state
      { q with events := p.events ++ q.events }

theorem observed {α : Type} (view : Obs → α) (send : Send) (p : Obs) :
    view (step false send p) ≠ view (step true send p) ↔
      p.exit = .returns .nil_ ∧ view (step false send p) ≠ view p := by
  obtain ⟨e,s,es⟩ := p
  cases e with
  | raises => simp [step]
  | returns v => cases v <;> simp [step]

theorem origin (p : Obs) (first : Send) :
    (step true first p).exit = .returns .nil_ ↔
      p.exit = .returns .nil_ ∨
      ∃ v, p.exit = .returns v ∧ v ≠ .nil_ ∧ (first v p.state).exit = .returns .nil_ := by
  obtain ⟨e,s,es⟩ := p
  cases e with
  | raises => simp [step]
  | returns v => cases v <;> simp [step]

theorem exact {α : Type} (view : Obs → α) (p : Obs) (first second : Send) :
    let q := step true first p
    view (step false second q) ≠ view (step true second q) ↔
      (p.exit = .returns .nil_ ∨
        ∃ v, p.exit = .returns v ∧ v ≠ .nil_ ∧ (first v p.state).exit = .returns .nil_) ∧
      view (step false second q) ≠ view q := by
  dsimp only
  rw [observed, origin]

-- Standard nil equality after a successfully evaluated, silent operand.
def nilComparison (other : Send) (rhs : Value) : Send := fun v s =>
  if v ≠ .nil_ then other v s else direct (if rhs = .nil_ then .other 1 else .false_) s

def branch (o : Obs) : Option Bool :=
  match o.exit with
  | .raises => none
  | .returns v => some (truthy v)

theorem comparisonBranch (other : Send) (rhs : Value) (p : Obs) :
    branch (step false (nilComparison other rhs) p) ≠ branch (step true (nilComparison other rhs) p) ↔
      p.exit = .returns .nil_ ∧ rhs = .nil_ := by
  rw [observed]
  obtain ⟨e,s,es⟩ := p
  cases e with
  | raises => simp
  | returns v => cases v <;> cases rhs <;> simp [branch, step, direct, nilComparison, truthy]

theorem comparisonValue (other : Send) (rhs : Value) (p : Obs) :
    (step false (nilComparison other rhs) p).exit ≠ (step true (nilComparison other rhs) p).exit ↔
      p.exit = .returns .nil_ := by
  rw [observed (fun o => o.exit)]
  obtain ⟨e,s,es⟩ := p
  cases e with
  | raises => simp
  | returns v => cases v <;> cases rhs <;> simp [step, direct, nilComparison]

#print axioms comparisonBranch
#print axioms comparisonValue
#print axioms exact
end Sigfactory.SafeChain
