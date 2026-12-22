import GuardedRoute

namespace Sigfactory.CallbackEffects
open GuardedRoute

abbrev Trace := List (Option Cell)
def Clean (t : Trace) := ∀ w ∈ t, w = none

structure Arg where
  supplied : Bool
  effects : Trace

-- Parameter order is evaluation order. Caller argument effects occur earlier.
def trace (args : List Arg) (body : Trace) : Trace :=
  match args with
  | [] => body
  | a :: rest =>
    (if a.supplied then [] else a.effects) ++ trace rest body

theorem cleanAppend (a b : Trace) : Clean (a ++ b) ↔ Clean a ∧ Clean b := by
  simp [Clean, or_imp, forall_and]

theorem exact (args : List Arg) (body : Trace) :
    Clean (trace args body) ↔ Clean body ∧
      ∀ a ∈ args, a.supplied = false → Clean a.effects := by
  induction args with
  | nil => simp [trace]
  | cons a rest ih =>
    cases h : a.supplied <;>
      simp [trace, h, cleanAppend, ih, and_left_comm]

theorem preserve (args : List Arg) (body : Trace) (v : Cell)
    (b : Clean body) (d : ∀ a ∈ args, a.supplied = false → Clean a.effects) :
    replay v (trace args body) = v :=
  stable v _ ((exact args body).mpr ⟨b, d⟩)

example : replay (some .string) (trace [⟨false, [some (some .array)]⟩] []) =
    some .array := rfl
example : replay (some .string) (trace [⟨true, [some (some .array)]⟩] []) =
    some .string := rfl

#print axioms exact
#print axioms preserve
end Sigfactory.CallbackEffects
