import SuperWrite
namespace Sigfactory.FrozenSuper
open ControllerRenders FallbackEffects SuperWrite

inductive Exit where
  | normal
  | parentError
  | frozenWrite
  deriving DecidableEq

-- The initial receiver is mutable. A parent may freeze it on either exit.
def observe (p : Obs) (frozen : Bool) : Exit × Bool × Nat × List Nat :=
  (match p.exit with | .returns _ => .normal | .raises => .parentError,
    frozen, p.state, p.events)

def delayed (write : Nat → Nat) (rhs : Value) (p : Obs) (frozen : Bool) :=
  match p.exit, frozen with
  | .returns _, true => (Exit.frozenWrite, true, p.state, p.events)
  | _, _ => observe (last write rhs p) frozen

theorem exact (write rhs a b fa fb) :
    observe a fa = delayed write rhs b fb ↔
      constructor a = constructor (last write rhs b) ∧ fa = fb ∧
        (fb = true → b.exit = .raises) := by
  obtain ⟨e, x, es⟩ := a
  obtain ⟨f, y, fs⟩ := b
  cases e <;> cases f <;> cases fa <;> cases fb <;>
    simp [observe, delayed, last, constructor]

#print axioms exact
end Sigfactory.FrozenSuper
