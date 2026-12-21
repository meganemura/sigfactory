import DelegationObservation

namespace Sigfactory.DelegationBootstrap
open DelegationTemplate GeneratedDelegation DelegationObservation Lookup PartialLookup

-- Events contain the compiled child identity and exact source equality
-- against the reviewed single literal def. No event on a cache hit.
structure Event where
  id : Nat
  reviewed : Bool

def capture (events : List Event) (installed : Option Nat) : Option Nat :=
  match events, installed with
  | [e], some id => if e.reviewed && e.id == id then some id else none
  | _, _ => none

theorem exact (events installed id) :
    capture events installed = some id ↔
      events = [⟨id,true⟩] ∧ installed = some id := by
  cases events with
  | nil => simp [capture]
  | cons e rest =>
    cases rest with
    | cons => simp [capture]
    | nil =>
      rcases e with ⟨eid,b⟩
      cases installed <;> cases b <;> simp [capture] <;> grind

-- This establishes the initial review premise for later observations.
theorem sound (events installed) (p : Pins) (st : State)
    (body : Nat → Body)
    (compiler : ∀ e ∈ events, e.reviewed = true → body e.id = .named .selector .selector)
    (captured : capture events installed = some p.named)
    (now : confirmed p st = true)
    (ys : List Lookup.Slot) (fits : Fits st.original ys) (f : Frame) :
    ∃ id, resolve ys = some id ∧ deliver f (body id) = some f ∧
      resolves p.target st.target := by
  have only := ((exact _ _ _).mp captured).1
  apply DelegationObservation.sound p st now body _ ys fits f
  exact compiler ⟨p.named,true⟩ (by simp [only]) rfl

#print axioms exact
#print axioms sound
end Sigfactory.DelegationBootstrap
