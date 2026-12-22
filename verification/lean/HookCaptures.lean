namespace Sigfactory.HookCaptures

-- One possible invocation context. The fields describe guard results
-- at evaluation time, not when the closure was installed.
structure Context where
  matchesName : Bool
  benign : Bool

def fires (c : Context) := c.matchesName && !c.benign

-- Preserve correlations. An empty report means missing evidence.
def skip (cases : List Context) :=
  !cases.isEmpty && cases.all (fun c => !fires c)

theorem exact (cases : List Context) :
    skip cases = true ↔ cases ≠ [] ∧
      ∀ c ∈ cases, c.matchesName = false ∨ c.benign = true := by
  simp [skip, fires, List.all_eq_true]

-- The guarded body may have arbitrary effects. Assume guard evaluation
-- itself leaves this observation unchanged.
def run {V : Type} (c : Context) (body : V → V) (v : V) :=
  if fires c then body v else v

theorem preserve (cases : List Context) (ok : skip cases = true)
    (c : Context) (covered : c ∈ cases) {V : Type} (body : V → V) (v : V) :
    run c body v = v := by
  have off := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 c covered
  simp at off
  simp [run, off]

theorem complete (cases : List Context) (present : cases ≠ [])
    (safe : ∀ c ∈ cases, ∀ body : Bool → Bool, run c body false = false) :
    skip cases = true := by
  rw [exact]
  refine ⟨present, ?_⟩
  intro c mem
  have h := safe c mem (fun _ => true)
  cases flag : c.matchesName <;> simp_all [run, fires]

#guard !skip []
#guard skip [⟨true, true⟩, ⟨false, false⟩]
#guard !skip [⟨true, true⟩, ⟨true, false⟩]
#print axioms preserve
#print axioms complete
end Sigfactory.HookCaptures
