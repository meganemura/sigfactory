import RangeLookup
import DefinitionEffects

namespace Sigfactory.RangeEffects
open RangeLookup DefinitionEffects DispatchEffects

-- One interval ending immediately before an inner dispatch.
structure Interval where
  effects : List Effect
  rows : List Row
  hooks : List String
  step : Step

def pass (region : List String) (name : String) (i : Interval) :=
  accept i.effects region name i.rows i.hooks

-- The effect extractor must cover every effective definition change,
-- including changes via aliases, hooks, and newly introduced ancestors.
def Covers (region : List String) (name : String) (i : Interval) :=
  ∀ v, i.step.prior.foldl update v ≠ v →
    Threat i.effects region name i.rows i.hooks

theorem stable (region name) (xs : List Interval) (id : Nat)
    (coverage : ∀ i ∈ xs, Covers region name i)
    (ok : xs.all (pass region name) = true) :
    accepts id (some id) (xs.map Interval.step) = true := by
  induction xs with
  | nil => rfl
  | cons i rest ih =>
    obtain ⟨head, tail⟩ := Bool.and_eq_true_iff.mp ok
    have same : i.step.prior.foldl update (some id) = some id := by
      apply Classical.byContradiction
      intro changed
      exact excludesThreat _ _ _ _ _ head (coverage i (by simp) _ changed)
    have tailOk := ih (fun j mem => coverage j (by simp [mem])) tail
    simp [accepts, same, tailOk]

#print axioms stable
end Sigfactory.RangeEffects
