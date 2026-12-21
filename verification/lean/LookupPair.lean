import PartialLookup
import ReceiverTransfer

namespace Sigfactory.LookupPair
open Lookup PartialLookup

abbrev Path := List (Option Slot)

-- Distinct revisions may have different lengths and unrelated holes.
-- Require agreement on a successful definition for every completion pair.
def stable (a b : Path) : Prop :=
  ∀ x y, Fits a x → Fits b y →
    ∃ id, resolve x = some id ∧ resolve y = some id

theorem exactPair (a b : Path) :
    ReceiverTransfer.reuse (winner a) (winner b) = true ↔ stable a b := by
  constructor
  · intro h x y hx hy
    cases ha : winner a <;> cases hb : winner b <;>
      simp [ha, hb, ReceiverTransfer.reuse] at h
    subst_vars
    exact ⟨_, sound hx ha, sound hy hb⟩
  · intro h
    obtain ⟨x, hx⟩ := fillable a
    obtain ⟨y, hy⟩ := fillable b
    obtain ⟨id, ax, by'⟩ := h x y hx hy
    have left : winner a = some id := by
      apply (exactWinner a id).mpr
      intro u hu
      obtain ⟨_, r, s⟩ := h u y hu hy
      exact r.trans (s.symm.trans by')
    have right : winner b = some id := by
      apply (exactWinner b id).mpr
      intro v hv
      obtain ⟨_, r, s⟩ := h x v hx hv
      exact s.trans (r.symm.trans ax)
    simp [left, right, ReceiverTransfer.reuse]

#print axioms exactPair
end Sigfactory.LookupPair
