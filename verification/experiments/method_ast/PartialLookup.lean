import Lookup

namespace PartialLookup
open Lookup

-- A hole represents one unobserved slot. Only the chain up to the
-- first winner matters. No claim about the source of that chain.
inductive Fits : List (Option Slot) → List Slot → Prop where
  | nil : Fits [] []
  | known {xs ys} (s : Slot) (h : Fits xs ys) : Fits (some s :: xs) (s :: ys)
  | hole {xs ys} (s : Slot) (h : Fits xs ys) : Fits (none :: xs) (s :: ys)

def winner : List (Option Slot) → Option Nat
  | some .miss :: rest => winner rest
  | some (.body id) :: _ => some id
  | _ => none

theorem sound {xs ys id} (fit : Fits xs ys) (hit : winner xs = some id) :
    resolve ys = some id := by
  induction fit with
  | nil => simp [winner] at hit
  | hole => simp [winner] at hit
  | known s _ ih =>
    cases s with
    | miss => exact ih hit
    | blocked => simp [winner] at hit
    | body => exact hit

theorem fillable (xs : List (Option Slot)) : ∃ ys, Fits xs ys := by
  induction xs with
  | nil => exact ⟨[], .nil⟩
  | cons s _ ih =>
    obtain ⟨ys, fit⟩ := ih
    cases s with
    | none => exact ⟨_, .hole .miss fit⟩
    | some s => exact ⟨_, .known s fit⟩

-- A blocked slot is a counterexample to any proposed deeper winner.
theorem complete {xs id} (all : ∀ ys, Fits xs ys → resolve ys = some id) :
    winner xs = some id := by
  induction xs with
  | nil => exact all [] .nil
  | cons s xs ih =>
    obtain ⟨ys, fit⟩ := fillable xs
    cases s with
    | none => exact all _ (.hole .blocked fit)
    | some slot =>
      cases slot with
      | miss => exact ih (fun zs h => all (.miss :: zs) (.known .miss h))
      | blocked => exact all _ (.known .blocked fit)
      | body k => exact all _ (.known (.body k) fit)

theorem exactWinner (xs : List (Option Slot)) (id : Nat) :
    winner xs = some id ↔ ∀ ys, Fits xs ys → resolve ys = some id :=
  ⟨fun hit _ fit => sound fit hit, complete⟩

#print axioms exactWinner
end PartialLookup
