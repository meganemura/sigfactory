import Reach

namespace Chain.Grants
open Reach

variable {Slot : Type} {g h : Rules Slot} {seed : Slot → Prop}

-- A grant may enable more rules, but keeps the entire input relation.
theorem persists (more : ∀ x, g.enabled x → h.enabled x)
    (same : ∀ x y, g.input x y ↔ h.input x y)
    {x} (known : Base g x) : Base h x := by
  induction known with
  | given e => contradiction
  | @rule x active _ ih =>
    exact .rule (more x active) fun y edge => ih y ((same x y).mpr edge)

theorem candidate (more : ∀ x, g.enabled x → h.enabled x)
    (same : ∀ x y, g.input x y ↔ h.input x y)
    {x} (known : Known h seed x) (fresh : ¬ Base h x) (notSeed : ¬ seed x) :
    ∃ y, g.input x y ∧ ¬ Base g y := by
  obtain ⟨y, edge, prior⟩ := incoming known fresh notSeed
  exact ⟨y, (same x y).mpr edge, fun b => prior (persists more same b)⟩

-- Every finite derivation entering a cycle consumes a seed in it.
theorem cycleSeed (cycle : Slot → Prop)
    (inside : ∀ x, cycle x → ∃ y, h.input x y ∧ cycle y)
    {x} (known : Known h seed x) (member : cycle x) :
    ∃ y, cycle y ∧ seed y := by
  induction known with
  | given givenSeed => exact ⟨_, member, givenSeed⟩
  | @rule x _ _ ih =>
    obtain ⟨y, edge, hy⟩ := inside x member
    exact ih y edge hy

#print axioms persists
#print axioms candidate
#print axioms cycleSeed
end Chain.Grants
