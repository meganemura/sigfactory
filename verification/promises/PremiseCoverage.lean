/- A premise excludes certain events. Dropping it must preserve every
   run admitted by the remaining premises, including runs no test visits. -/
namespace Sigfactory.PremiseCoverage

variable {Row Event : Type}

def Holds (breaks : Row → Event → Bool) (r : Row) (run : List Event) : Prop :=
  ∀ e ∈ run, breaks r e = false

def Entails (breaks : Row → Event → Bool) (possible : List Event → Prop)
    (kept : List Row) (target : Row) : Prop :=
  ∀ run, possible run → (∀ r ∈ kept, Holds breaks r run) → Holds breaks target run

-- A witness must be a possible run. Its other events matter too.
theorem separate {breaks : Row → Event → Bool} {possible : List Event → Prop}
    {kept : List Row} {target : Row} {run : List Event}
    (real : possible run) (others : ∀ r ∈ kept, Holds breaks r run)
    (fails : ∃ e ∈ run, breaks target e = true) :
    ¬ Entails breaks possible kept target := by
  obtain ⟨e, mem, bad⟩ := fails
  intro implication
  have ok := implication run real others e mem
  simp [bad] at ok

#print axioms separate

-- A retained premise may rule out just one part of the target.
theorem residual {breaks : Row → Event → Bool} {kept : List Row}
    {run : List Event} {target : Row} (inside : Event → Bool)
    (covered : ∀ e, inside e = true → breaks target e = true →
      ∃ r ∈ kept, breaks r e = true)
    (others : ∀ r ∈ kept, Holds breaks r run) :
    Holds breaks target run ↔ ∀ e ∈ run, inside e = false → breaks target e = false := by
  refine ⟨fun h e m _ => h e m, ?_⟩
  intro rest e m
  cases h : inside e with
  | false => exact rest e m h
  | true =>
    cases bad : breaks target e with
    | false => rfl
    | true =>
      obtain ⟨r, hr, fails⟩ := covered e h bad
      exact absurd (others r hr e m) (by simp [fails])

#print axioms residual

-- No singleton or independence assumption. A violation can occur only
-- on runs that also violate a retained premise, even at another event.
theorem coverage {breaks : Row → Event → Bool} {possible : List Event → Prop}
    {kept : List Row} {target : Row} :
    Entails breaks possible kept target ↔
      ∀ e, breaks target e = true → ∀ run, possible run → e ∈ run →
        ∃ r ∈ kept, ∃ x ∈ run, breaks r x = true := by
  constructor
  · intro implies e bad run real mem
    cases hit : kept.any (fun r => run.any (breaks r)) with
    | true =>
      obtain ⟨r, hr, found⟩ := List.any_eq_true.mp hit
      exact ⟨r, hr, List.any_eq_true.mp found⟩
    | false =>
      have clean : ∀ r ∈ kept, Holds breaks r run := by
        intro r hr x hx
        cases badX : breaks r x with
        | false => rfl
        | true => exact (List.any_eq_false.mp hit r hr (List.any_eq_true.mpr ⟨x, hx, badX⟩)).elim
      exact (separate real clean ⟨e, mem, bad⟩ implies).elim
  · intro covered run real others e mem
    cases bad : breaks target e with
    | false => rfl
    | true =>
      obtain ⟨r, hr, x, hx, fails⟩ := covered e bad run real mem
      exact absurd (others r hr x hx) (by simp [fails])

#print axioms coverage

-- One isolated witness per row also rules out implications from any
-- subset of the other rows. The checker needs no enumeration of subsets.
def isolates [DecidableEq Row] (breaks : Row → Event → Bool)
    (rows : List Row) (witness : Row → Event) : Bool :=
  rows.all fun r => breaks r (witness r) &&
    rows.all fun s => decide (s = r) || !(breaks s (witness r))

theorem indispensable [DecidableEq Row] {breaks : Row → Event → Bool}
    {rows : List Row} {witness : Row → Event} {possible : List Event → Prop}
    (checked : isolates breaks rows witness = true)
    {target : Row} (mem : target ∈ rows) (real : possible [witness target])
    {kept : List Row} (sub : kept ⊆ rows) (missing : target ∉ kept) :
    ¬ Entails breaks possible kept target := by
  obtain ⟨bad, rest⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp checked target mem)
  apply separate real _ ⟨witness target, by simp, bad⟩
  intro r hr e he
  rw [List.mem_singleton.mp he]
  have ne : r ≠ target := fun eq => missing (eq ▸ hr)
  simpa [ne] using List.all_eq_true.mp rest r (sub hr)

#print axioms indispensable

end Sigfactory.PremiseCoverage

namespace Sigfactory.PremiseCoverage.Names

-- Project a library call onto the facts used by two name checks.
structure Call where
  suppliedByApp : Bool
  inAppText : Bool
  inLibraryText : Bool
  publicAppMethod : Bool

inductive Rule where
  | supplied | dispatched

def violation : Rule → Call → Bool
  | .supplied, c => c.suppliedByApp && !c.inAppText
  | .dispatched, c => c.publicAppMethod && !c.inAppText && !c.inLibraryText

-- Under the app's promise about names it hands to a library, only
-- names from elsewhere still need checking at public dispatch.
theorem remainingCalls {run : List Call} (given : Holds violation .supplied run) :
    Holds violation .dispatched run ↔
      ∀ c ∈ run, c.suppliedByApp = false → violation .dispatched c = false := by
  apply residual (kept := [.supplied]) Call.suppliedByApp
  · intro c supplied bad
    refine ⟨.supplied, by simp, ?_⟩
    simp [violation, supplied]
    simp [violation] at bad
    exact bad.1.2
  · simpa using given

#print axioms remainingCalls

-- A library can compute a name itself. This is a counterexample in the
-- projection only, unless the caller can establish reachability.
theorem independentName {possible : List Call → Prop}
    (real : possible [⟨false, false, false, true⟩]) :
    ¬ Entails violation possible [.supplied] .dispatched := by
  apply separate real
  · simp [Holds, violation]
  · simp [violation]

#print axioms independentName

end Sigfactory.PremiseCoverage.Names
