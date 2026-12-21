-- Scope: zero or one positional argument, no keywords or destructuring.
namespace Sigfactory.YieldNilDiff

inductive Consumer where
  | missing | ignore | one | rest | optional (fallback : Nat)
  | strictZero | strictOne
  deriving DecidableEq

inductive Observation where
  | missingBlock | arityError | bound (values : List Nat)
  deriving DecidableEq, Repr

-- Zero denotes nil. Observe binding, before the consumer body executes.
def bind (c : Consumer) (arg : Option Nat) : Observation :=
  match c with
  | .missing => .missingBlock
  | .ignore => .bound []
  | .one => .bound [arg.getD 0]
  | .rest => .bound arg.toList
  | .optional d => .bound [arg.getD d]
  | .strictZero => if arg.isSome then .arityError else .bound []
  | .strictOne => match arg with | none => .arityError | some x => .bound [x]

def preserves : Consumer → Bool
  | .missing | .ignore | .one => true
  | .optional d => d == 0
  | _ => false

theorem exact (c : Consumer) :
    preserves c = true ↔ bind c none = bind c (some 0) := by
  cases c <;> simp [preserves, bind]

-- A caller can discard the difference. Require the same observation
-- function on both sides. Side-effectful defaults are outside this model.
theorem caller {α : Type} (observe : Observation → α) (c : Consumer)
    (ok : preserves c = true) :
    observe (bind c none) = observe (bind c (some 0)) :=
  congrArg observe ((exact c).mp ok)

theorem all_callers (cs : List Consumer) :
    cs.all preserves = true ↔ ∀ c ∈ cs, bind c none = bind c (some 0) := by
  simp [List.all_eq_true, exact]

#print axioms exact
#print axioms caller
#print axioms all_callers
end Sigfactory.YieldNilDiff
