import PrimitiveSend
import PartialLookup

namespace Sigfactory.SendLookup
open Lookup PartialLookup PrimitiveSend NewBinding

abbrev Snapshot := List (Option Slot)

def classify (pin : Nat) (xs : Snapshot) : Route :=
  if winner xs == some pin then .primitive else .unknown

theorem precise (pin : Nat) (xs : Snapshot) :
    classify pin xs = .primitive ↔ ∀ ys, Fits xs ys → resolve ys = some pin := by
  rw [← exactWinner]
  simp [classify]

-- Only the effective primitive has to preserve the selector tail.
theorem retained (pin : Nat) (all : List Snapshot) (xs : Snapshot) (ys : List Slot)
    (represented : xs ∈ all) (fits : Fits xs ys)
    (form : Form) (s : Shape) (k : Keywords) (actual : List Nat) (keys : List String)
    (primitive : resolve ys = some pin → delivers .primitive form actual keys)
    (binds : Binds s k actual.length keys) :
    keep (all.map (classify pin)) form s k = true := by
  apply PrimitiveSend.sound _ _ _ _ (classify pin xs) actual keys
    (List.mem_map_of_mem represented) _ binds
  cases h : classify pin xs with
  | primitive => exact primitive ((precise _ _).mp h ys fits)
  | unknown => cases form <;> trivial

theorem invalidate (pin : Nat) (all : List Snapshot) (xs : Snapshot) (ys : List Slot)
    (represented : xs ∈ all) (fits : Fits xs ys) (changed : resolve ys ≠ some pin)
    (form : Form) (s : Shape) (k : Keywords) :
    keep (all.map (classify pin)) form s k = true := by
  have bad : classify pin xs = .unknown := by
    cases h : classify pin xs with
    | unknown => rfl
    | primitive => exact False.elim (changed ((precise _ _).mp h ys fits))
  have mem : Route.unknown ∈ all.map (classify pin) := List.mem_map.mpr ⟨xs, represented, bad⟩
  unfold PrimitiveSend.keep
  split <;> simp [mem]

#print axioms precise
#print axioms retained
#print axioms invalidate
end Sigfactory.SendLookup
