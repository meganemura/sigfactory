import RecordBranches
import PredicateReuse

namespace Sigfactory.RecordCorrelation
open RecordMerge PredicateTree

abbrev Arms := Bool → Cell

def paired (base patch : Arms) :=
  [choose (base true) (patch true), choose (base false) (patch false)]

theorem exact (base patch z) :
    z ∈ paired base patch ↔ ∃ b, choose (base b) (patch b) = z := by
  simp [paired, Bool.exists_bool, eq_comm, or_comm]

theorem subset (base patch) :
    paired base patch ⊆ possible [base true, base false] [patch true, patch false] := by
  intro z hz
  obtain ⟨b, rfl⟩ := (exact ..).mp hz
  exact (membership ..).mpr ⟨patch b, by cases b <;> simp, base b, by cases b <;> simp, rfl⟩

theorem stable (base patch : Arms) (old new : Nat → Option Bool) (e : Expr) (b c xs ys)
    (first : decideTree old e = some (b,xs))
    (second : decideTree new e = some (c,ys))
    (same : ∀ i ∈ xs, new i = old i) :
    choose (base b) (patch c) ∈ paired base patch := by
  rw [reuse old new e b xs first same] at second
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Option.some.inj second)
  exact (exact ..).mpr ⟨_, rfl⟩

-- Precise fallback criterion if guard stability cannot be established.
theorem independent (base patch : Arms) :
    (∀ b c, choose (base b) (patch c) ∈ paired base patch) ↔
    choose (base true) (patch false) ∈ paired base patch ∧
    choose (base false) (patch true) ∈ paired base patch := by
  constructor
  · exact fun h => ⟨h true false, h false true⟩
  · rintro ⟨tf, ft⟩ b c
    cases b <;> cases c
    · exact (exact ..).mpr ⟨false, rfl⟩
    · exact ft
    · exact tf
    · exact (exact ..).mpr ⟨true, rfl⟩

#print axioms stable
#print axioms independent
end Sigfactory.RecordCorrelation
