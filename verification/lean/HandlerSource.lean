import GuardedHandler
namespace Sigfactory.HandlerSource
open GuardedHandler

inductive Test where
  | empty
  | count (n : Nat)

def lower (key : String) (test : Test) : Rule :=
  .guarded ⟨key, match test with | .empty => 0 | .count n => n⟩

-- True means the modifier return did not fire and bare super is reached.
def delegates (key : String) (test : Test) (name : String) (args : List α) :=
  if name = key then
    match test with
    | .empty => !args.isEmpty
    | .count n => args.length != n
  else true

theorem correct (key test name) (args : List α) :
    delegates key test name args = !handles (lower key test) name args.length := by
  by_cases h : name = key
  · subst name
    apply Bool.eq_iff_iff.mpr
    cases test <;> cases args <;> simp [delegates, handles, lower] <;> omega
  · simp [delegates, h, lower, handles, Ne.symm h]

#print axioms correct
end Sigfactory.HandlerSource
