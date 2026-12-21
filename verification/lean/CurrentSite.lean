import CurrentCopy

namespace Sigfactory.CurrentSite
open CurrentCopy

-- All sites in one checker bucket (same snapshot, path, line and name).
-- Each alternative supplies a finite trace for the live store observation.
structure Site where
  traces : List (List Write)

def check (bucket : List Site) (s k : Nat) :=
  !bucket.isEmpty && bucket.all fun site => !site.traces.isEmpty && site.traces.all fun xs => clearOf xs s k

theorem exactCheck (bucket s k) :
    check bucket s k = true ↔ bucket ≠ [] ∧
    ∀ site ∈ bucket, site.traces ≠ [] ∧ ∀ xs ∈ site.traces, clearOf xs s k = true := by
  simp [check, List.all_eq_true]

theorem retained (bucket s k) (ok : check bucket s k = true)
    (site : Site) (covered : site ∈ bucket)
    (xs : List Write) (represented : xs ∈ site.traces) (h : Heap) :
    xs.foldl applyWrite h s k = h s k :=
  frame xs s k h (((exactCheck bucket s k).mp ok).2 site covered |>.2 xs represented)

example : check [⟨[]⟩] 1 2 = false := by decide
example : check [⟨[[]]⟩] 1 2 = true := by decide
example : check [⟨[[]]⟩, ⟨[[⟨1,2,none⟩]]⟩] 1 2 = false := by decide

#print axioms retained
end Sigfactory.CurrentSite
