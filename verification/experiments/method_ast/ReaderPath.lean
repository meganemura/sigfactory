import PartialLookup

namespace ReaderPath
open PartialLookup Lookup

structure Step where
  expected : Nat
  slots : List (Option Slot)

def passes (path : List Step) :=
  path.all fun s => winner s.slots == some s.expected

inductive FitsPath : List Step → List (List Slot) → Prop where
  | nil : FitsPath [] []
  | cons {s : Step} {ss c cs} : Fits s.slots c → FitsPath ss cs → FitsPath (s :: ss) (c :: cs)

-- Each reviewed forwarding body returns exactly the next call's result.
-- A different target can have any result, including a different nil tag.
def run {α : Type} (value other : α) : List Step → List (List Slot) → α
  | [], [] => value
  | s :: ss, c :: cs =>
    if resolve c = some s.expected then run value other ss cs else other
  | _, _ => other

theorem transfer {α : Type} {path chains} (value other : α)
    (ok : passes path = true) (fits : FitsPath path chains) :
    run value other path chains = value := by
  induction fits with
  | nil => rfl
  | cons fit _ ih =>
    simp [passes] at ok
    rw [run, sound fit ok.1, if_pos rfl]
    exact ih (by simpa [passes] using ok.2)

theorem preserve {α : Type} {left right l r} {a b : α} (x y : α)
    (same : a = b) (p : passes left = true) (q : passes right = true)
    (hl : FitsPath left l) (hr : FitsPath right r) :
    run a x left l = run b y right r := by
  rw [transfer a x p hl, transfer b y q hr, same]

#print axioms preserve
end ReaderPath
