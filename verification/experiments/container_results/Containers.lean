import DeriveRbs

namespace Containers
open Sigfactory.CoreRuby Sigfactory.CoreRuby.Chain

theorem namedMember (tags : List Ty) (name : ClassId)
    (member : Ty.named name ∈ tags) : (ofUnion tags).resolved = false := by
  induction tags with
  | nil => simp at member
  | cons x xs ih =>
    rcases List.mem_cons.mp member with h | h
    · subst x
      cases xs <;> simp [ofUnion, ofTy, Rbs.resolved]
    · cases xs with
      | nil => simp at h
      | cons y ys =>
        have tail := ih h
        rw [ofUnion, Rbs.resolved, tail]
        all_goals simp

theorem noEmission (tags : List Ty) (name : ClassId)
    (member : Ty.named name ∈ tags) : emit (some (ofUnion tags)) = none := by
  simp [emit, namedMember tags name member]

-- If two sources have identical observations, a deterministic decoder
-- cannot recover distinct exact shapes for both from those observations.
theorem indistinguishable {Source Observation Shape : Type}
    (observe : Source → Observation) (shape : Source → Shape)
    (a b : Source) (same : observe a = observe b) (different : shape a ≠ shape b)
    (decode : Observation → Shape) :
    ¬ (decode (observe a) = shape a ∧ decode (observe b) = shape b) := by
  rintro ⟨ha, hb⟩
  exact different (ha.symm.trans ((congrArg decode same).trans hb))

end Containers
