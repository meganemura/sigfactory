import PublicForward
namespace Sigfactory.RespondBranch
open PublicForward Lookup

-- The observer supplies truthiness of respond_to? at the guard.
-- The second delegate read may have a different dispatch snapshot.
inductive Step where
  | parent
  | send (target : Route)
  deriving DecidableEq

def step (answer : Bool) (entries : List Entry) (handlers : List Slot) :=
  if answer then Step.send (route entries handlers) else Step.parent

def certify (answer : Option Bool) (entries : List Entry) (snap : List (Option Slot)) :=
  match answer with
  | none => none
  | some false => some Step.parent
  | some true => (certifyRoute entries snap).map Step.send

theorem exactStep (answer entries snap target) :
    certify answer entries snap = some target ↔
      ∀ b, (answer = none ∨ answer = some b) →
        ∀ ys, PartialLookup.Fits snap ys → step b entries ys = target := by
  obtain ⟨ys, fit⟩ := PartialLookup.fillable snap
  cases answer with
  | none =>
    constructor
    · intro h; contradiction
    · intro h
      have x := h true (.inl rfl) ys fit
      have y := h false (.inl rfl) ys fit
      rw [← y] at x
      contradiction
  | some b =>
    cases b with
    | false =>
      simp [certify, step]
      exact ⟨fun h _ _ => h, fun h => h ys fit⟩
    | true =>
      cases target with
      | parent =>
        simp [certify, step, Option.map_eq_some_iff]
        exact ⟨ys, fit⟩
      | send r => simp [certify, step, Option.map_eq_some_iff, routeComplete]

#print axioms exactStep
end Sigfactory.RespondBranch
