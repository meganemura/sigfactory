import NewBinding

namespace Sigfactory.PrimitiveSend
open NewBinding

-- Each alternative is one possible effective dispatch. A primitive
-- consumes the selector exactly once and preserves the remaining list.
inductive Route where
  | primitive
  | unknown
  deriving DecidableEq

inductive Form where
  | direct (selector : Nat) (args : List Nat)
  | spread | forwarded | delayed | keywords | opaque
  deriving DecidableEq

def count : Form → Option Nat
  | .direct _ args => some args.length
  | _ => none

-- Unknown evidence admits an arbitrary argument transformation.
def delivers (route : Route) (form : Form) (actual : List Nat) (keys : List String) : Prop :=
  match route, form with
  | .primitive, .direct _ args => actual = args ∧ keys = []
  | _, _ => True

def keep (routes : List Route) (form : Form) (s : Shape) (k : Keywords) : Bool :=
  match count form with
  | none => true
  | some n => routes.isEmpty || routes.contains .unknown || takes s k n []

theorem directTooFew (s : Shape) (k : Keywords) (selector : Nat) (args actual : List Nat)
    (keys : List String) (direct : delivers .primitive (.direct selector args) actual keys)
    (short : args.length < lower s) : ¬ Binds s k actual.length keys := by
  obtain ⟨rfl, rfl⟩ := direct
  have no : ¬ Accepts s actual.length := by rw [bounds]; omega
  cases k <;> simp [Binds, no]

-- The concrete entry must occur through a represented route and the
-- selected ordinary method must actually bind the delivered arguments.
theorem sound (routes : List Route) (form : Form) (s : Shape) (k : Keywords)
    (r : Route) (actual : List Nat) (keys : List String)
    (represented : r ∈ routes) (sent : delivers r form actual keys)
    (entered : Binds s k actual.length keys) : keep routes form s k = true := by
  cases form <;> try rfl
  cases r with
  | unknown => simp [keep, count, represented]
  | primitive =>
    obtain ⟨rfl, rfl⟩ := sent
    simp [keep, count, (exact_shape _ _ _ _).mpr entered]

example : keep [.primitive] (.direct 0 []) ⟨1,0,false,0⟩ .hash = false := by decide
example : keep [.primitive, .unknown] (.direct 0 []) ⟨1,0,false,0⟩ .hash = true := by decide
example : delivers .unknown (.direct 0 []) [1] [] ∧ Binds ⟨1,0,false,0⟩ .hash 1 [] := by
  exact ⟨trivial, (exact_shape _ _ _ _).mp (by decide)⟩

#print axioms directTooFew
#print axioms sound
end Sigfactory.PrimitiveSend
