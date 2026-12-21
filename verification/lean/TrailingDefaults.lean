import TrailingOverloads
namespace Sigfactory.TrailingDefaults
open ParameterPositions TrailingOverloads

-- Normal values of one optional slot in a fixed-arity alternative.
-- The default predicate may depend on the supplied prefix length.
def slotType {α : Type} (s : Shape) (k i : Nat)
    (provided : α → Prop) (fallback : Nat → α → Prop) (v : α) : Prop :=
  match atSlot s (arity s k) .opt i with
  | some _ => provided v
  | none => fallback k v

theorem body_iff {α : Type} (s : Shape) (i : Nat) (hi : i < s.optional)
    (provided result : α → Prop) (fallback : Nat → α → Prop) :
    (∀ k ∈ variants s, ∀ v, slotType s k i provided fallback v → result v) ↔
      (∀ v, provided v → result v) ∧ (∀ k, k ≤ i → ∀ v, fallback k v → result v) := by
  simp only [slotType]
  constructor
  · intro h
    constructor
    · have mem : i + 1 ∈ variants s := by simp [variants]; omega
      have hv := h _ mem
      simpa [positions s _ mem, reference] using hv
    · intro k le
      have mem : k ∈ variants s := by simp [variants]; omega
      have hv := h _ mem
      simpa [positions s _ mem, reference, Nat.not_lt.mpr le] using hv
  · rintro ⟨passed, omitted⟩ k mem
    rw [positions s k mem]
    by_cases h : i < k
    · simpa [reference, h] using passed
    · simpa [reference, h] using omitted k (Nat.le_of_not_lt h)

#print axioms body_iff
end Sigfactory.TrailingDefaults
