import PartialLookup
import LiteralObservation

namespace ConstantObservation
open Lookup LiteralObservation

-- Slots are supplied in lexical *constant* lookup order. A body ID
-- denotes a binding generation, not the name or the underlying object.
structure Evidence where
  slots : List (Option Slot)
  current : String

def acceptsTarget (id : Nat) (target : String) (e : Evidence) :=
  PartialLookup.winner e.slots == some id && e.current == target

def observe (chain : List Slot) (contents : Nat → String) (input : Option String) :=
  (resolve chain).map (fun id => matchesLiteral (contents id) input)

theorem reuse (target : String) (id : Nat) (e : Evidence)
    (ok : acceptsTarget id target e = true)
    (chain : List Slot) (fit : PartialLookup.Fits e.slots chain)
    (contents : Nat → String) (snapshot : contents id = e.current)
    (input : Option String) :
    observe chain contents input = some (matchesLiteral target input) := by
  simp only [acceptsTarget, Bool.and_eq_true, beq_iff_eq] at ok
  simp [observe, PartialLookup.sound fit ok.1, snapshot, ok.2]

-- Equal comparison behavior does not require binding identity.
theorem equivalent (a b : String) :
    (∀ input, matchesLiteral a input = matchesLiteral b input) ↔ a = b := by
  constructor
  · intro h
    have same := h (some a)
    simpa [matchesLiteral] using same
  · rintro rfl input
    rfl

example : acceptsTarget 1 "paid" ⟨[some (.body 2)], "paid"⟩ = false := by decide
example : acceptsTarget 1 "paid" ⟨[some (.body 1)], "sent"⟩ = false := by decide
example : acceptsTarget 1 "paid" ⟨[none, some (.body 1)], "paid"⟩ = false := by decide

#print axioms reuse
#print axioms equivalent
end ConstantObservation
