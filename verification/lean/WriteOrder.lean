import FrozenSuper
namespace Sigfactory.WriteOrder
open ControllerRenders FallbackEffects

inductive Exit where
  | normal | parentError | rhsError | frozenWrite
  deriving DecidableEq

structure Result where
  exit : Exit
  frozen : Bool
  state : Nat
  events : List Nat
  deriving DecidableEq

abbrev Action := Bool → Nat → Result

def thenDo (a : Result) (next : Action) : Result :=
  if a.exit = .normal then
    let b := next a.frozen a.state
    { b with events := a.events ++ b.events }
  else a

-- The RHS executes before the frozen-write check. Its state and
-- external effects remain observable even when the store fails.
def assign (rhs : Obs) (frozen : Bool) (write : Value → Nat → Nat) : Result :=
  match rhs.exit with
  | .raises => ⟨.rhsError, frozen, rhs.state, rhs.events⟩
  | .returns v =>
    if frozen then ⟨.frozenWrite, true, rhs.state, rhs.events⟩
    else ⟨.normal, false, write v rhs.state, rhs.events⟩

def parent (p : Obs) (frozen : Bool) : Result :=
  ⟨match p.exit with | .returns _ => .normal | .raises => .parentError,
   frozen, p.state, p.events⟩

def liftExit : FrozenSuper.Exit → Exit
  | .normal => .normal
  | .parentError => .parentError
  | .frozenWrite => .frozenWrite

theorem pure (p : Obs) (f : Bool) (v : Value) (w : Nat → Nat) :
    thenDo (parent p f) (fun frozen s => assign (direct v s) frozen (fun _ => w)) =
      (let (e, b, s, es) := FrozenSuper.delayed w v p f
       Result.mk (liftExit e) b s es) := by
  obtain ⟨e, s, es⟩ := p
  cases e <;> cases f <;>
    simp [thenDo, parent, assign, direct, FrozenSuper.delayed, FrozenSuper.observe,
      SuperWrite.last, liftExit]

theorem firstFailure (a : Result) (next : Action) (h : a.exit ≠ .normal) :
    thenDo a next = a := by simp [thenDo, h]

theorem distinguish (a b : Result) (p q : Action) (i j : Nat) (xs ys : List Nat)
    (ha : a.events = i :: xs) (hb : b.events = j :: ys) (hne : i ≠ j) :
    thenDo a p ≠ thenDo b q := by
  intro eq
  have h := congrArg Result.events eq
  unfold thenDo at h
  split at h <;> split at h <;> simp [ha, hb, hne] at h

theorem normalExact (a b : Result) (p q : Action)
    (ha : a.exit = .normal) (hb : b.exit = .normal) :
    thenDo a p = thenDo b q ↔
      let x := p a.frozen a.state
      let y := q b.frozen b.state
      x.exit = y.exit ∧ x.frozen = y.frozen ∧ x.state = y.state ∧
        a.events ++ x.events = b.events ++ y.events := by
  simp [thenDo, ha, hb]

-- Regroup receiver/argument effects without reordering them. Values
-- needed by later actions must be represented in the threaded state.
theorem assoc (a : Result) (b c : Action) :
    thenDo (thenDo a b) c =
      thenDo a (fun f s => thenDo (b f s) c) := by
  by_cases h : a.exit = .normal
  · by_cases g : (b a.frozen a.state).exit = .normal <;>
      simp [thenDo, h, g, List.append_assoc]
  · simp [thenDo, h]

#print axioms pure
#print axioms distinguish
#print axioms normalExact
#print axioms assoc
end Sigfactory.WriteOrder
