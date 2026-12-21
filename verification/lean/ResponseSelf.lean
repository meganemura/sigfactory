import FormatSelection

namespace Sigfactory.ResponseSelf
open FormatSelection

-- The arm payload here is the captured receiver identity. A bare
-- registration counts as a possible receiver even when it has no body.
inductive Event where
  | register (key : Nat)
  | quiet
  | expose (receiver : Nat)
  deriving DecidableEq

structure State where
  arms : List Arm
  writes : List Nat

-- A transfer can install any stored block on a different receiver.
-- Record potential direct write receivers, even if a later step raises.
def step (controller : Nat) (s : State) : Event → State
  | .register k => {s with arms := s.arms ++ [(k, controller)]}
  | .quiet => s
  | .expose r => if s.arms.isEmpty then s else {s with writes := s.writes ++ [r]}

def closed (events : List Event) : Bool :=
  events.all fun e => match e with
    | .expose _ => false
    | _ => true

def tracked (controller : Nat) (s : State) : Prop :=
  ∀ r ∈ s.writes ++ s.arms.map Prod.snd, r = controller

theorem preserve (controller : Nat) (events : List Event) (s : State)
    (start : tracked controller s) (ok : closed events = true) :
    tracked controller (events.foldl (step controller) s) := by
  induction events generalizing s with
  | nil => exact start
  | cons e es ih =>
    simp only [closed, List.all_cons, Bool.and_eq_true] at ok
    apply ih _ _ ok.2
    cases e with
    | quiet => exact start
    | expose => simp at ok
    | register =>
      simp [tracked, step, List.mem_append] at start ⊢
      grind

def finish (s : State) (key : Nat) :=
  s.writes ++ (select s.arms key).toList

theorem direct (controller key : Nat) (events : List Event)
    (ok : closed events = true) (r : Nat)
    (hit : r ∈ finish (events.foldl (step controller) ⟨[], []⟩) key) :
    r = controller := by
  generalize hs : events.foldl (step controller) ⟨[], []⟩ = s at hit
  have h := preserve controller events ⟨[], []⟩ (by simp [tracked]) ok
  rw [hs] at h
  apply h
  rcases List.mem_append.mp hit with earlier | last
  · exact List.mem_append_left _ earlier
  · apply List.mem_append_right
    apply covered _ key
    cases he : select s.arms key <;> simp [he] at last <;> simp_all

example : finish ([Event.register 1, .expose 2].foldl (step 1) ⟨[], []⟩) 1 = [2, 1] := rfl
#print axioms direct
end Sigfactory.ResponseSelf
