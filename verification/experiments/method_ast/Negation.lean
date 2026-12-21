import Truthiness
import Lookup

namespace Negation
open Truthiness Lookup

-- Selector-local identifiers: zero denotes the reviewed BasicObject#!.
-- All other definitions have unconstrained normal results.
def invoke (chain : List Slot) (x custom : Value) : Option Value :=
  match resolve chain with
  | none => none
  | some 0 => some (if truth x then .falseValue else .trueValue)
  | some (_ + 1) => some custom

theorem standard {chain i} (ok : accepts chain i 0 = true)
    (x custom : Value) :
    invoke chain x custom = some (if truth x then .falseValue else .trueValue) := by
  unfold invoke
  rw [sound ok]

theorem inverted {chain i} (ok : accepts chain i 0 = true)
    {x custom y : Value} (run : invoke chain x custom = some y) :
    (y = .falseValue ∨ y = .trueValue) ∧ truth y = !truth x := by
  rw [standard ok] at run
  cases h : truth x <;> simp [h] at run <;> subst y <;> simp [truth, h]

theorem shadowed (rest : List Slot) (x custom : Value) :
    invoke (.body 1 :: rest) x custom = some custom := by rfl

example : accepts [.body 1, .body 0] 1 0 = false := by decide
example : accepts [.blocked, .body 0] 1 0 = false := by decide
#print axioms inverted
end Negation
