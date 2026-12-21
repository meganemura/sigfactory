import ParameterPositions
namespace Sigfactory.TrailingOverloads
open ParameterPositions

-- One fixed-arity alternative for each supplied optional prefix.
def variants (s : Shape) := List.range (s.optional + 1)
def arity (s : Shape) (k : Nat) := s.required + k + s.trailing

theorem complete (s : Shape) (fixed : s.rest = false) (n : Nat) :
    Accepts s n ↔ ∃ k ∈ variants s, n = arity s k := by
  rw [bounds]
  simp only [fixed, Bool.false_eq_true, false_or, variants, List.mem_range, arity, upper, lower]
  constructor
  · intro h
    exact ⟨n - (s.required + s.trailing), by omega, by omega⟩
  · rintro ⟨k, hk, rfl⟩
    omega

theorem uniqueVariant (s : Shape) (k j : Nat) (eq : arity s k = arity s j) :
    k = j := by unfold arity at eq; omega

theorem positions (s : Shape) (k : Nat) (valid : k ∈ variants s)
    (slot : Slot) (i : Nat) :
    atSlot s (arity s k) slot i = reference s k 0 slot i := by
  simp only [variants, List.mem_range] at valid
  apply match_exact
  exact ⟨by omega, Or.inl rfl, Or.inl rfl, rfl⟩

#print axioms complete
#print axioms uniqueVariant
#print axioms positions
end Sigfactory.TrailingOverloads
