import RollbackObject
namespace Sigfactory.RevisionGuard
open Sigfactory.RollbackObject

structure Row where
  data : Version
  revision : Nat
  deriving DecidableEq

inductive Edit where
  | write (value : Nat)
  | replace (value : Nat)
  | silent (value : Nat)

def step (r : Row) : Edit → Row
  | .write v => ⟨⟨r.data.generation, v⟩, r.revision + 1⟩
  | .replace v => ⟨⟨r.data.generation + 1, v⟩, 0⟩
  | .silent v => ⟨⟨r.data.generation, v⟩, r.revision⟩

inductive Guard where
  | key | marker | revision | both

def accepts (g : Guard) (old now : Row) : Bool :=
  match g with
  | .key => true
  | .marker => now.data.marker == old.data.marker
  | .revision => now.revision == old.revision
  | .both => (guardedRead old.data.generation (some now.data)).isSome &&
             now.revision == old.revision

def attempt (g : Guard) (old : Row) (history : List Edit) (desired : Nat) :=
  let now := history.foldl step old
  if accepts g old now then (true, step now (.write desired)) else (false, now)

def tracked : Edit → Bool
  | .silent _ => false
  | _ => true

-- Increasing generations model fresh insertion labels. Revisions may reset.
def ahead (a b : Row) : Prop :=
  a.data.generation < b.data.generation ∨
  (a.data.generation = b.data.generation ∧ a.revision < b.revision)

theorem staysAhead (a b : Row) (xs : List Edit) (h : ahead a b) :
    ahead a (xs.foldl step b) := by
  induction xs generalizing b with
  | nil => exact h
  | cons x xs ih =>
    apply ih
    cases x <;> simp [step, ahead] at * <;> omega

theorem exactGuard (r : Row) (xs : List Edit) :
    accepts .both r (xs.foldl step r) = true ↔ xs.all (fun x => !tracked x) = true := by
  induction xs generalizing r with
  | nil => simp [accepts, guardedRead]
  | cons x xs ih =>
    cases h : tracked x with
    | false =>
      cases x <;> simp [tracked] at h
      rename_i v
      simpa [accepts, step, tracked] using ih (step r (.silent v))
    | true =>
      have inc : ahead r (step r x) := by
        cases x <;> simp [tracked, ahead, step] at *
      have gap := staysAhead r _ xs inc
      simp [accepts, guardedRead, h]
      unfold ahead at gap
      grind

theorem trackedExact (r : Row) (xs : List Edit) (all : xs.all tracked = true) :
    accepts .both r (xs.foldl step r) = true ↔ xs = [] := by
  rw [exactGuard]
  cases xs <;> simp_all

#print axioms trackedExact

theorem markerDiff (r : Row) (xs : List Edit) (m : Nat) (all : xs.all tracked = true) :
    attempt .marker r xs m ≠ attempt .both r xs m ↔
      xs ≠ [] ∧ (xs.foldl step r).data.marker = r.data.marker := by
  have h := trackedExact r xs all
  by_cases empty : xs = []
  · subst xs
    simp [attempt, accepts, guardedRead]
  · have miss : accepts .both r (xs.foldl step r) = false := by grind
    simp [attempt, miss, empty]
    simp [accepts]

#print axioms markerDiff
end Sigfactory.RevisionGuard
