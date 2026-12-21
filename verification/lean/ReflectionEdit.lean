import RespondBranch
namespace Sigfactory.ReflectionEdit
open Lookup PublicForward RespondBranch

-- One fixed selector, ordinary respond_to? without include_private.
-- The hook may mutate the delegate even when it answers false.
structure State where
  receiver : Nat
  entries : List Entry
  fallbackSlots : List Slot

structure Hook where
  answer : Bool
  after : State

def guard (first : State) (hook : Hook) : Bool × State :=
  match direct first.entries with
  | some _ => (true, first)
  | none => (hook.answer, hook.after)

def dispatch (g : Bool × State) : Step :=
  step g.1 g.2.entries g.2.fallbackSlots

-- Identity matters even when two receivers share a method table.
def observe (g : Bool × State) := (g.2.receiver, dispatch g)

theorem reuse (a b : Bool × State) :
    observe a = observe b ↔ a.2.receiver = b.2.receiver ∧ a.1 = b.1 ∧
      (a.1 = true → route a.2.entries a.2.fallbackSlots =
        route b.2.entries b.2.fallbackSlots) := by
  rcases a with ⟨_ | _, x⟩ <;> rcases b with ⟨_ | _, y⟩ <;>
    simp [observe, dispatch, step]

theorem bypass (s : State) (h h' id) (hit : direct s.entries = some id) :
    guard s h = guard s h' := by simp [guard, hit]

theorem refreshed (s : State) (h : Hook) (miss : direct s.entries = none) :
    guard s h = (h.answer, h.after) := by simp [guard, miss]

#print axioms reuse
end Sigfactory.ReflectionEdit
