import PartialLookup

namespace FinderConstant
open Lookup PartialLookup

-- Each segment supplies a lookup chain in the namespace chosen by the
-- preceding segment. The initial namespace represents lexical lookup.
def walk (chains : List (Nat → List Slot)) (start : Nat) : Option Nat :=
  match chains with
  | [] => some start
  | f :: fs => (resolve (f start)).bind (walk fs)

abbrev Hop := Nat × List (Option Slot)

def check : List Hop → Nat → Option Nat
  | [], start => some start
  | (owner, slots) :: rest, start =>
    if owner = start then (winner slots).bind (check rest) else none

def fits : List Hop → List (Nat → List Slot) → Prop
  | [], [] => True
  | (owner, slots) :: rest, f :: fs => Fits slots (f owner) ∧ fits rest fs
  | _, _ => False

theorem sound {path chains start target}
    (fit : fits path chains) (ok : check path start = some target) :
    walk chains start = some target := by
  induction path generalizing chains start with
  | nil => cases chains <;> simp_all [fits, check, walk]
  | cons hop rest ih =>
    obtain ⟨owner, slots⟩ := hop
    cases chains with
    | nil => contradiction
    | cons f fs =>
      simp only [check] at ok
      split at ok
      · subst owner
        cases h : winner slots with
        | none => simp [h] at ok
        | some id =>
          simp [h] at ok
          rw [walk, PartialLookup.sound fit.1 h]
          exact ih fit.2 ok
      · contradiction

#print axioms sound
end FinderConstant
