import ArgumentBinding

namespace Sigfactory.RelayArity
open ArgumentBinding

-- None means the syntax is unsupported, never an exclusion.
structure Candidate where
  shape : Option Shape
  checked : Bool

def covered (ps : List Param) (sites : List Candidate) :=
  sites.all fun row => row.checked || (row.shape.any fun c => !takes ps c)

theorem exactCoverage (ps sites) :
    covered ps sites = true ↔
    ∀ r ∈ sites, (∀ c, r.shape = some c → Binds ps c) → r.checked = true := by
  simp only [covered, List.all_eq_true]
  apply forall_congr'
  intro r
  apply forall_congr'
  intro _
  cases h : r.shape <;> cases r.checked <;> simp [← takes_iff_binds]

theorem unchecked {σ : Type} (ps sites) (ok : covered ps sites = true)
    (r : Candidate) (mem : r ∈ sites) (missing : r.checked = false)
    (body : σ → σ) (s : σ) :
    ∃ c, r.shape = some c ∧ callStep ps c body s = .argumentError s := by
  have dis := List.all_eq_true.mp ok _ mem
  cases h : r.shape with
  | none => simp [missing, h] at dis
  | some c =>
    simp [missing, h] at dis
    exact ⟨c, rfl, unbound_call_runs_nothing ps c body s (by simp [← takes_iff_binds, dis])⟩

#guard !covered [.req] [⟨none, false⟩]
#guard !covered [.req] [⟨some ⟨0, [1]⟩, false⟩]
#guard covered [.req, .req, .keyreq 1] [⟨some ⟨1, []⟩, false⟩]
#print axioms exactCoverage
#print axioms unchecked
end Sigfactory.RelayArity
