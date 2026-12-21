import SavePredicate
namespace Sigfactory.ReceiptClaim
open SavePredicate

-- Prechecks may be stale. Only the unique insertion result at the
-- serialized write point determines ownership. Busy is not a conflict.
inductive Attempt where
  | busy
  | write (sawAbsent commits : Bool)

def execute {α : Type} (trustPrecheck : Bool) (f : α → α) (s : Ledger α) :
    Attempt → Ledger α
  | .busy => s
  | .write absent commits =>
    let inserted := !s.recorded
    let apply := if trustPrecheck then absent else inserted
    if !commits then s else
      ⟨if apply then f s.value else s.value, true, s.applications + apply.toNat⟩

def abstractStep {α : Type} : Attempt → Action α
  | .busy => .attempt false
  | .write _ commits => .attempt commits

theorem refine {α : Type} (f : α → α) (s : Ledger α) (xs : List Attempt) :
    xs.foldl (execute false f) s = (xs.map abstractStep).foldl (advance f) s := by
  induction xs generalizing s with
  | nil => rfl
  | cons e xs ih =>
    simp only [List.foldl_cons, List.map_cons, ih]
    congr 1
    obtain ⟨v, r, n⟩ := s
    cases e with
    | busy => rfl
    | write a c => cases c <;> cases r <;> rfl

theorem once {α : Type} (f : α → α) (a : α) (xs : List Attempt) :
    (execute false f (xs.foldl (execute false f) ⟨a, false, 0⟩) (.write true true)).applications = 1 := by
  have h := refine f ⟨a, false, 0⟩ (xs ++ [.write true true])
  simp only [List.foldl_append, List.map_append, List.map_cons, List.map_nil,
    List.foldl_cons, List.foldl_nil, abstractStep] at h
  rw [h]
  exact oneApplication f a _

def race (trust first second : Bool) :=
  let s := [Attempt.busy, .write true first, .write true second].foldl
    (execute trust Nat.succ) ⟨0, false, 0⟩
  (s.recorded, s.applications)

theorem duplicate (trust first second : Bool) :
    (race trust first second).2 = 2 ↔ trust = true ∧ first = true ∧ second = true := by
  cases trust <;> cases first <;> cases second <;> decide

#print axioms once
#print axioms duplicate

def succeeds : Attempt → Bool
  | .busy => false
  | .write _ commits => commits

theorem progress {α : Type} (f : α → α) (s : Ledger α) (xs : List Attempt) :
    (xs.foldl (execute false f) s).recorded = (s.recorded || xs.any succeeds) := by
  induction xs generalizing s with
  | nil => simp
  | cons e xs ih =>
    cases e with
    | busy => simp [execute, succeeds, ih]
    | write absent ok => cases ok <;> simp [execute, succeeds, ih]

theorem countExact {α : Type} (f : α → α) (a : α) (xs : List Attempt) :
    (xs.foldl (execute false f) ⟨a, false, 0⟩).applications = (xs.any succeeds).toNat := by
  have inv := bounded f ⟨a, false, 0⟩ (xs.map abstractStep) rfl
  rw [← refine, progress] at inv
  simpa using inv

#print axioms countExact
end Sigfactory.ReceiptClaim
