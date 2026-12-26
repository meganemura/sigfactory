import PremiseRoots

/- PatchLeaks.compare deletes a fresh entry only by consuming an old
entry. Its two matching passes may disagree on names or locations. With
an empty baseline neither can delete anything. Use the baseline actually
read under the current boot facts, before filtering for advice. -/
namespace Sigfactory.PatchCoverage
open Promises

-- One match consumes one occurrence on each side. No identity assumption
-- on the matching policy is necessary for the empty baseline theorem.
inductive Compare : Nat → Nat → Nat → Prop where
  | finish (old current) : Compare old current current
  | pair {old current fresh} : Compare old current fresh →
      Compare (old+1) (current+1) fresh

theorem unmatched {old current fresh} (h : Compare old current fresh) :
    current ≤ old + fresh := by
  induction h <;> omega

theorem preserved {p : Program} {pr : Promises} {lines : Flow.Lines}
    {names : Flow.Names} {code : List Flow.Op} {input : Flow.Inputs}
    {trace : List Observation} {current : List (Sum Leak Flow.Place)}
    (ord : ordered p = true) (ran : Did p (ordinary trace))
    (sent : crossing trace = Flow.run input names code)
    (covered : ∀ l ∈ combined p pr lines names code, l ∈ current)
    (delta : Compare 0 current.length 0) :
    ∀ e ∈ trace, respects p pr lines e := by
  have empty : current = [] := List.length_eq_zero_iff.mp (Nat.eq_zero_of_le_zero (unmatched delta))
  apply Classical.byContradiction
  intro bad
  obtain ⟨a, x, b, rfl, prev, broken⟩ := PremiseRoots.firstFailure bad
  have mem := covered _ (first_break_in_combined ord ran sent prev broken)
  simp [empty] at mem

-- A single new result leak with no suggested edit. Returning success
-- on empty advice would miss it. Test fresh.empty? before filtering.
theorem noAdvice : Compare 0 1 1 ∧ ([none] : List (Option String)).filterMap id = [] ∧
    ¬ Compare 0 1 0 :=
  ⟨.finish _ _, rfl, fun h => absurd (unmatched h) (by decide)⟩

#print axioms unmatched
#print axioms preserved
#print axioms noAdvice
end Sigfactory.PatchCoverage
