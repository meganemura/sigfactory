import FallbackDiff
namespace Sigfactory.FallbackEffects
open ControllerRenders

structure Obs where
  exit : Outcome
  state : Nat
  events : List Nat
  deriving DecidableEq

def direct (v : Value) (s : Nat) : Obs := ⟨.returns v, s, []⟩

-- Compare @override || super with @override.nil? ? super : @override.
-- Both evaluations start with the same inputs. The second read is
-- stable, and the nil? predicate is standard and effect-free.
def original (v : Value) (s : Nat) (parent : Obs) :=
  if truthy v then direct v s else parent

def edited (v : Value) (s : Nat) (parent : Obs) :=
  if v = .nil_ then parent else direct v s

theorem exact (v s parent) :
    original v s parent = edited v s parent ↔
      v ≠ .false_ ∨ (parent.exit = .returns .false_ ∧
        parent.state = s ∧ parent.events = []) := by
  cases parent
  cases v <;> simp [original, edited, direct, truthy]

-- An arbitrary caller projection may ignore some components.
theorem observed {α : Type} (view : Obs → α) (v s parent) :
    view (original v s parent) = view (edited v s parent) ↔
      v ≠ .false_ ∨ view parent = view (direct .false_ s) := by
  cases v <;> simp [original, edited, truthy]


theorem pureBridge (env : SuperResult.Env) (s : Nat) :
    (FallbackDiff.result env [.body 0,.body 1]).map Outcome.returns =
      some (original (env 0) s (direct (env 1) s)).exit := by
  cases h : truthy (env 0) <;>
    simp [FallbackDiff.result, SuperResult.run, FallbackDiff.bodies, original, direct, h]

theorem increment (v s exit events) :
    original v s ⟨exit,s+1,events⟩ = edited v s ⟨exit,s+1,events⟩ ↔
      v ≠ .false_ := by
  rw [exact]
  simp

#print axioms exact
#print axioms observed
#print axioms increment
end Sigfactory.FallbackEffects
