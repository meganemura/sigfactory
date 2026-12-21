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

inductive Route where
  | invoke (id : Nat)
  | missing (handler : Option Nat)
  deriving DecidableEq

def route (xs : List Entry) (fallback : List Slot) : Route :=
  match direct xs with
  | some id => .invoke id
  | none => .missing (resolve fallback)

-- An explicit declaration matching inherited visibility installs no
-- local entry in the simple subclass fragment. Compare all three modes.
inductive Mode where
  | pub | priv | prot
  deriving DecidableEq

def inherited (initial declared current : Mode) (id : Nat) : List Entry :=
  [if initial = declared then .miss else .delegate (declared == .pub),
   .body (current == .pub) id]

theorem route_exact (initial declared current : Mode) (id : Nat) (fb : List Slot) :
    route (inherited initial declared current id) fb =
      if (if initial = declared then current else declared) = .pub
      then .invoke id else .missing (resolve fb) := by
  cases initial <;> cases declared <;> cases current <;> rfl

theorem reuse (xs ys : List Entry) (fb gb : List Slot) (id : Nat)
    (x : resolve (xs.map bodySlot) = some id)
    (y : resolve (ys.map bodySlot) = some id) :
    route xs fb = route ys gb ↔
      access xs = access ys ∧ (access xs = false → resolve fb = resolve gb) := by
  unfold route
  rw [split xs, split ys, x, y]
  cases access xs <;> cases access ys <;> simp

#print axioms route_exact
#print axioms reuse
end Sigfactory.PublicForward
