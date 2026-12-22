import IvarInduction
namespace Sigfactory.IvarCopy
open IvarInduction RecordClosure

inductive Tag where
  | missing | saved | fresh
  deriving DecidableEq

def code : Tag → Nat
  | .missing => 0
  | .saved => 1
  | .fresh => 2

def dup : Tag → Tag
  | .missing => .missing
  | _ => .fresh

abbrev Frame := Tag × Tag
def visible (s : Frame) (a : Nat) :=
  a = code s.1 ∨ a = 4 + code s.2

-- The copy edge is guarded by reaching-write evidence in the precise model.
inductive Event where
  | loadLeft | loadRight | duplicate | copy

def run (s : Frame) : Event → Frame
  | .loadLeft => (.saved, s.2)
  | .loadRight => (s.1, .saved)
  | .duplicate => (s.1, dup s.1)
  | .copy => (s.2, s.2)

def graph (precise : Bool) :=
  if precise then cycle.filter (fun r => r.1 != 2) else cycle

def edge (precise : Bool) (s t : Frame) :=
  ∃ e, (precise = true → e = Event.copy → s.2 = .saved) ∧ t = run s e

theorem covers (precise : Bool) (s t) (h : edge precise s t) :
    Covered visible (graph precise) s t := by
  obtain ⟨e, guardCopy, rfl⟩ := h
  intro a seen
  cases e with
  | loadLeft =>
    rcases seen with rfl | keep
    · exact .inr ⟨(1, []), by cases precise <;> decide, rfl, by simp⟩
    · exact .inl (.inr keep)
  | loadRight =>
    rcases seen with keep | rfl
    · exact .inl (.inl keep)
    · exact .inr ⟨(5, []), by cases precise <;> decide, rfl, by simp⟩
  | duplicate =>
    rcases seen with keep | rfl
    · exact .inl (.inl keep)
    · refine .inr ⟨(4 + code (dup s.1), [code s.1]), ?_, rfl, ?_⟩
      · cases s.1 <;> cases precise <;> decide
      · simp [visible]
  | copy =>
    rcases seen with rfl | keep
    · refine .inr ⟨(code s.2, [4 + code s.2]), ?_, rfl, ?_⟩
      · cases precise with
        | false => cases s.2 <;> decide
        | true => rw [guardCopy rfl rfl]; decide
      · simp [visible]
    · exact .inl (.inr keep)

theorem guarded (s : Frame)
    (reach : Reach (fun t => t = (.missing, .missing)) (edge true) s) :
    s.1 ≠ .fresh := by
  have inv := invariant visible (graph true) _ _ (by
    intro t ht a seen
    subst t
    rcases seen with rfl | rfl <;> decide) (covers true) s reach
  intro bad
  have h := inv 2 (.inl (by rw [bad]; rfl))
  exact (by decide : 2 ∉ solve (graph true)) h

example : (run (run (run (.missing, .missing) .loadLeft) .duplicate) .copy).1 = .fresh := rfl
#print axioms guarded
end Sigfactory.IvarCopy
