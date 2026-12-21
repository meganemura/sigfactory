import PartialLookup
namespace Sigfactory.PublicForward
open Lookup PartialLookup

-- Ordinary public_send, before method_missing. A visibility-only
-- entry delegates to the next body without repeating access checks.
inductive Entry where
  | miss | stop | delegate (visible : Bool) | body (visible : Bool) (id : Nat)

def bodySlot : Entry → Slot
  | .miss | .delegate _ => .miss
  | .stop => .blocked
  | .body _ id => .body id

def access : List Entry → Bool
  | [] | .stop :: _ => false
  | .miss :: xs => access xs
  | .delegate v :: _ | .body v _ :: _ => v

def direct : List Entry → Option Nat
  | [] | .stop :: _ => none
  | .miss :: xs => direct xs
  | .delegate v :: xs => if v then resolve (xs.map bodySlot) else none
  | .body v id :: _ => if v then some id else none

theorem split (xs : List Entry) :
    direct xs = if access xs then resolve (xs.map bodySlot) else none := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> simp [direct, access, bodySlot, resolve, ih]

theorem certified (xs : List Entry) (snap id)
    (fits : Fits snap (xs.map bodySlot)) (hit : winner snap = some id) :
    direct xs = some id ↔ access xs = true := by
  rw [split, PartialLookup.sound fits hit]
  cases access xs <;> simp

#print axioms certified
end Sigfactory.PublicForward
