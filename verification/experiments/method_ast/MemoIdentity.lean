import MemoEffects

namespace MemoIdentity
open Truthiness MemoConstructor MemoEffects MemoResult

-- One aligned observation of record-valued results. Ids are local to
-- their execution. The index identifies a caller variable or read.
structure Read where
  index : Nat
  before : Value
  afterEdit : Value

def changed (a b : Read) : Bool :=
  decide (a.before = b.before) != decide (a.afterEdit = b.afterEdit)

def diff : List Read → List (Nat × Nat)
  | [] => []
  | a :: rest =>
    ((rest.filter (changed a)).map fun b => (a.index, b.index)) ++ diff rest

-- Chronological pairs of observations available to the caller.
def preserves : List Read → Prop
  | [] => True
  | a :: rest =>
    (∀ b ∈ rest, a.before = b.before ↔ a.afterEdit = b.afterEdit) ∧ preserves rest

theorem exact (xs : List Read) : diff xs = [] ↔ preserves xs := by
  induction xs with
  | nil => simp [diff, preserves]
  | cons a rest ih =>
    simp [diff, preserves, ih, List.filter_eq_nil_iff, changed, eq_iff_iff]

-- Labels are chronological read positions, unique within the trace.
def witness (i j : Nat) : List Read → Prop
  | [] => False
  | a :: rest =>
    (∃ b ∈ rest, ¬ (a.before = b.before ↔ a.afterEdit = b.afterEdit) ∧
      a.index = i ∧ b.index = j) ∨ witness i j rest

theorem reports (xs : List Read) (i j : Nat) :
    (i, j) ∈ diff xs ↔ witness i j xs := by
  induction xs with
  | nil => simp [diff, witness]
  | cons a rest ih =>
    simp [diff, witness, ih, changed, and_assoc, eq_iff_iff]

#print axioms reports

theorem typed (m : Nat) {e x y} (r : Runs e x y)
    (accepted : transfer m (safe m x) e = true) (id : Nat) :
    tag (memo m id y) = .named m := by
  have ok := sound m r _ _root_.id accepted
  cases h : truth y with
  | false => simp [memo, orElse, h, tag]
  | true => simpa [safe, memo, orElse, h] using ok

-- Keeping the cached object vs resetting and rebuilding it.
theorem reset (m first second : Nat) (fresh : first ≠ second) :
    let old := Value.record m first
    let kept := memo m first old
    let rebuilt := memo m second .nil
    tag kept = tag rebuilt ∧
      diff [⟨0, old, old⟩, ⟨1, kept, rebuilt⟩] = [(0, 1)] := by
  simp [diff, changed, memo, orElse, truth, tag, fresh]

#print axioms exact
#print axioms typed
#print axioms reset
end MemoIdentity
