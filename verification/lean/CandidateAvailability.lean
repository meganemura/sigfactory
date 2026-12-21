import Candidates
namespace Withdrawal.CandidateAvailability
open Candidates

-- A missing owner blocks the controller fallback only. This is not
-- proof that other candidate sources for the same key are absent.
def available (model singleton configured route controller owner : Bool) :=
  model || (!singleton && (configured || route || (controller && owner)))

theorem missingOwner (model singleton configured route controller : Bool) :
    available model singleton configured route controller false =
      (model || (!singleton && (configured || route))) := by simp [available]

example : available false false false true true false = true := rfl

theorem selected (c rs g initial k) (ok : checks c rs g initial = true) :
    k ∈ initial ↔ ∃ r ∈ rs, r.key = k ∧ Authorized c r := by
  have h := exact_table c rs g initial ok
  constructor
  · intro hk
    obtain ⟨r, before, later, split, key, auth, _⟩ := h.1 k hk
    exact ⟨r, by rw [split]; simp, key, auth⟩
  · rintro ⟨r, hr, rfl, auth⟩
    exact h.2 r hr auth

theorem absent (c rs g initial out k)
    (ok : checks c rs g initial = true)
    (best : Greatest g initial out)
    (missing : ∀ r ∈ rs, r.key = k → r.actual = none) :
    k ∉ initial ∧ k ∉ out := by
  have no : k ∉ initial := by
    intro hk
    obtain ⟨r, hr, key, auth⟩ := (selected c rs g initial k ok).mp hk
    have shape := auth.1.1.2
    rw [missing r hr key] at shape
    contradiction
  exact ⟨no, fun h => no (best.1 h)⟩

#print axioms missingOwner
#print axioms selected
#print axioms absent
end Withdrawal.CandidateAvailability
