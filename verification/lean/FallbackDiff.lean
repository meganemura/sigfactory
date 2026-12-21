import SuperResult
namespace Sigfactory.FallbackDiff
open SuperResult ControllerRenders

-- Compare the chosen values even when the two sides take different arms.
def same (a b c d : Value) : Bool :=
  if truthy a then
    if truthy c then a == c else a == d
  else
    if truthy c then b == c else b == d

def bodies : Nat → Body := fun i => if i == 0 then .fallback 0 else .terminal 1

def result (env : Env) (slots : List Lookup.Slot) :=
  (run bodies env slots).map Prod.fst

theorem exact (old fresh : Env) :
    same (old 0) (old 1) (fresh 0) (fresh 1) = true ↔
    result old [.body 0,.body 1] = result fresh [.body 0,.miss,.body 1] := by
  cases a : truthy (old 0) <;> cases b : truthy (fresh 0) <;>
    simp [same, result, run, bodies, a, b]

-- Return equality alone can hide an added call into the parent.
example : same (.string 0) .nil_ .false_ (.string 0) = true := by decide
#print axioms exact
end Sigfactory.FallbackDiff
