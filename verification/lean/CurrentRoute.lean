import PartialLookup
import CurrentCopy

namespace Sigfactory.CurrentRoute
open Lookup PartialLookup CurrentCopy

-- Four snapshots at their respective call times. The reader lookup starts
-- on the selected object, including its singleton chain.
structure Hop where
  snapshot : List (Option Slot)
  actual : List Slot
  pin : Nat

def matchesPin (h : Hop) := winner h.snapshot == some h.pin

inductive Read (delegate select reader index : Hop) (heap : Heap)
    (store key : Nat) : Option Nat → Prop where
  | standard : Read delegate select reader index heap store key (heap store key)
  | other (h : Hop) (mem : h ∈ [delegate, select, reader, index])
      (different : resolve h.actual ≠ some h.pin) (value : Option Nat) :
      Read delegate select reader index heap store key value

theorem retained (d i r x : Hop) (heap : Heap) (store key : Nat)
    (writes : List Write) (value : Option Nat)
    (fits : ∀ h ∈ [d,i,r,x], Fits h.snapshot h.actual)
    (ok : [d,i,r,x].all matchesPin = true)
    (disjoint : clearOf writes store key = true)
    (read : Read d i r x (writes.foldl applyWrite heap) store key value) :
    value = heap store key := by
  cases read with
  | standard => exact frame writes store key heap disjoint
  | other h mem diff =>
    have pin := List.all_eq_true.mp ok h mem
    exact False.elim (diff (PartialLookup.sound (fits h mem) (by simpa [matchesPin] using pin)))

example : matchesPin ⟨[none, some (.body 1)], [.body 2, .body 1], 1⟩ = false := by decide
#print axioms retained
end Sigfactory.CurrentRoute
