import SendLookup

namespace Sigfactory.SelectorBound
open Lookup PartialLookup SendLookup PrimitiveSend

-- None is unrestricted. A path's guard must constrain the final selector
-- at dispatch, after argument evaluation and all intervening writes.
abbrev Bound := Option (List String)
def allows (b : Bound) (name : String) : Bool :=
  match b with
  | none => true
  | some names => names.contains name

structure Path where
  entry : Bound
  guard : Bound
  lookup : Snapshot

def keepName (pin : Nat) (p : Path) (name : String) : Bool :=
  classify pin p.lookup == .unknown || (allows p.entry name && allows p.guard name)

-- Any wrapper can retarget a call. Only the pinned primitive preserves
-- the selector. Indirect dispatch requires separate edges.
def possible (pin : Nat) (p : Path) (name : String) : Prop :=
  ∃ ys, Fits p.lookup ys ∧
    (resolve ys = some pin → allows p.entry name = true ∧ allows p.guard name = true)

theorem completion (xs : Snapshot) : ∃ ys, Fits xs ys := by
  induction xs with
  | nil => exact ⟨[], .nil⟩
  | cons x xs ih =>
    obtain ⟨ys,h⟩ := ih
    cases x with
    | none => exact ⟨_, .hole .miss h⟩
    | some s => exact ⟨_, .known s h⟩

theorem exact (pin : Nat) (p : Path) (name : String) :
    keepName pin p name = true ↔ possible pin p name := by
  cases h : classify pin p.lookup with
  | primitive =>
    simp only [keepName, h, Bool.and_eq_true_iff, beq_iff_eq,
      reduceCtorEq, Bool.or_eq_true, false_or]
    constructor
    · intro ok
      obtain ⟨ys, fit⟩ := completion p.lookup
      exact ⟨ys, fit, fun _ => ok⟩
    · rintro ⟨ys, fit, ok⟩
      exact ok ((precise _ _).mp h ys fit)
  | unknown =>
    have bad : ¬ ∀ ys, Fits p.lookup ys → resolve ys = some pin := by
      rw [← precise, h]
      simp
    obtain ⟨ys, notAll⟩ := Classical.not_forall.mp bad
    have fit : Fits p.lookup ys := Classical.byContradiction (fun no => notAll (fun f => False.elim (no f)))
    have diff : resolve ys ≠ some pin := fun eq => notAll (fun _ => eq)
    exact iff_of_true (by simp [keepName, h]) ⟨ys, fit, fun eq => False.elim (diff eq)⟩

-- Missing path evidence never authorizes exclusion.
def retain (pin : Nat) (paths : List Path) (name : String) :=
  paths.isEmpty || paths.any (fun p => keepName pin p name)

theorem excluded (pin : Nat) (paths : List Path) (name : String) :
    retain pin paths name = false ↔ paths ≠ [] ∧ ∀ p ∈ paths, ¬ possible pin p name := by
  simp [retain, ← exact]

#print axioms excluded
end Sigfactory.SelectorBound
