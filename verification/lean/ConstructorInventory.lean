import ArgumentBinding
import ConstructorWitness

namespace Sigfactory.ConstructorInventory
open ConstructorWitness NewBinding

-- Distinguish sites even when their arguments look identical.
structure Located where
  index : Nat
  args : Site

def params : List ArgumentBinding.Param := [.keyreq 0, .keyreq 1]

def encode (names : List String) (c : Located) : ArgumentBinding.Shape :=
  ⟨c.args.count, c.args.keys.map (fun key => names.idxOf key)⟩

def compatible (names : List String) (c : Located) : Bool :=
  c.args.spread || ArgumentBinding.takes params (encode names c)

def localFit (c : Located) := keep true c.args.spread pos kw c.args.count c.args.keys

-- Both binding models must select just the source location observed by
-- the checker. Either semantics suffices to establish the input bound.
theorem inputs (sites : List Located) (names : List String) (target : Located)
    (selectedA : sites.filter (compatible names) = [target])
    (selectedB : sites.filter localFit = [target])
    {V : Type} (nullable : V → Prop) (enters : Located → V → V → Prop)
    (entry : ∀ c u d, enters c u d →
      ArgumentBinding.Binds params (encode names c) ∨ Binds pos kw c.args.count c.args.keys)
    (source : ∀ u d, enters target u d → nullable u ∧ nullable d)
    (c : Located) (inSource : c ∈ sites) (u d : V) (h : enters c u d) :
    c = target ∧ nullable u ∧ nullable d := by
  have same : c = target := by
    rcases entry c u d h with ha | hb
    · have fits : compatible names c = true := by
        simp [compatible, ArgumentBinding.takes_iff_binds, ha]
      have m := List.mem_filter.mpr ⟨inSource, fits⟩
      rwa [selectedA, List.mem_singleton] at m
    · have fits : localFit c = true := by simp [localFit, keep, exact_shape, hb]
      have m := List.mem_filter.mpr ⟨inSource, fits⟩
      rwa [selectedB, List.mem_singleton] at m
  exact ⟨same, source u d (same ▸ h)⟩


-- A second site of the same shape must not collapse into the first.
private def repeated : List Located := [⟨0, caller⟩, ⟨1, caller⟩]
#guard (repeated.filter (compatible ["username", "doc_path"])).length == 2
#guard (repeated.filter localFit).length == 2

end Sigfactory.ConstructorInventory
