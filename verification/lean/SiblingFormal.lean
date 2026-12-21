import SiblingEntry
namespace Sigfactory.SiblingFormal
open Defaults SiblingEntry

theorem projectKey (actual : Named) (key x : Nat)
    (hit : actual.lookup key = some x) (ks : Packet)
    (declared : (ks.lookup key).isSome = true) :
    (ks.map fun (k,d) => (k, (value actual k d).getD 0)).lookup key = some x := by
  induction ks with
  | nil => simp at declared
  | cons head tail ih =>
    rcases head with ⟨k,d⟩
    by_cases h : key = k
    · subst k
      simp [value, hit]
    · simp [List.lookup, beq_eq_false_iff_ne.mpr h] at declared ⊢
      apply ih; simpa using declared

theorem retained (params : Params) (pos : List Nat) (packet : Packet)
    (values : Nat → Nat) (key x : Nat) (frame : Args)
    (unique : select key packet = [some x])
    (bound : bindArgs params ⟨pos, realize packet values⟩ = .ok frame) :
    frame.kw.lookup key = some x := by
  unfold bindArgs at bound
  split at bound <;> try contradiction
  split at bound <;> try contradiction
  split at bound <;> try contradiction
  rename_i noUnknown
  have hit := literal key x packet values unique
  have present : (realize packet values |>.lookup key).isSome = true := by simp [hit]
  simp at present
  obtain ⟨v, hv⟩ := present
  simp only [List.any_eq_true, not_exists, not_and] at noUnknown
  have declared : (params.keywords.lookup key).isSome = true := by
    simpa using noUnknown (key, v) hv
  cases bound
  exact projectKey _ _ _ (literal key x packet values unique) _ declared

#print axioms retained
end Sigfactory.SiblingFormal
