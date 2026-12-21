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

-- Outer none means unknown. Inner none means known absence.
def fallback : List (Option Slot) → Option (Option Nat)
  | [] | some .blocked :: _ => some none
  | none :: _ => none
  | some .miss :: xs => fallback xs
  | some (.body k) :: _ => some (some k)

theorem fallbackExact (xs : List (Option Slot)) (target : Option Nat) :
    fallback xs = some target ↔ ∀ ys, Fits xs ys → resolve ys = target := by
  induction xs with
  | nil =>
    constructor
    · intro h ys fit
      cases fit
      exact Option.some.inj h
    · intro h
      exact congrArg some (h [] .nil)
  | cons s xs ih =>
    obtain ⟨ys, fit⟩ := fillable xs
    cases s with
    | none =>
      constructor
      · intro h; contradiction
      · intro h
        have a : none = target := h _ (.hole .blocked fit)
        have b : some 0 = target := h _ (.hole (.body 0) fit)
        simp [← a] at b
    | some slot =>
      cases slot with
      | miss =>
        rw [fallback, ih]
        constructor
        · intro h zs hz
          cases hz with
          | known _ ht => simpa only [resolve] using h _ ht
        · intro h zs hz
          exact h (.miss :: zs) (.known .miss hz)
      | blocked =>
        constructor
        · intro h zs hz
          cases hz
          exact Option.some.inj h
        · intro h
          exact congrArg some (h _ (.known .blocked fit))
      | body k =>
        constructor
        · intro h zs hz
          cases hz
          exact Option.some.inj h
        · intro h
          exact congrArg some (h _ (.known (.body k) fit))

def certifyRoute (entries : List Entry) (snap : List (Option Slot)) : Option Route :=
  match direct entries with
  | some id => some (.invoke id)
  | none => (fallback snap).map Route.missing

theorem routeComplete (entries snap target) :
    certifyRoute entries snap = some target ↔
      ∀ ys, Fits snap ys → route entries ys = target := by
  obtain ⟨ys, fit⟩ := fillable snap
  unfold certifyRoute route
  cases direct entries with
  | some id =>
    exact ⟨fun h _ _ => Option.some.inj h, fun h => congrArg some (h ys fit)⟩
  | none =>
    cases target with
    | invoke id =>
      constructor
      · intro h; cases e : fallback snap <;> simp [e] at h
      · intro h; specialize h ys fit; contradiction
    | missing id =>
      simp [Option.map_eq_some_iff, fallbackExact]

example : certifyRoute [.body true 7] [none] = some (.invoke 7) := rfl
example : certifyRoute [.body false 7] [none, some (.body 8)] = none := rfl
example : certifyRoute [] [some .blocked, none] = some (.missing none) := rfl
example : certifyRoute [] [some (.body 8), none] = some (.missing (some 8)) := rfl

#print axioms routeComplete
end Sigfactory.PublicForward
