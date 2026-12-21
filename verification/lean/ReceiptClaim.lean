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

-- An explicit ActiveRecord::Rollback is caught by the inner call.
-- In a joinable parent only a separate savepoint undoes inner writes.
def survives (outerCommit savepoint innerRollback inside : Bool) : Bool :=
  outerCommit && !(savepoint && innerRollback && inside)

theorem splitExact (outerCommit savepoint innerRollback dataInside receiptInside : Bool) :
    survives outerCommit savepoint innerRollback dataInside ≠
      survives outerCommit savepoint innerRollback receiptInside ↔
    outerCommit = true ∧ savepoint = true ∧ innerRollback = true ∧
      dataInside ≠ receiptInside := by
  cases outerCommit <;> cases savepoint <;> cases innerRollback <;>
    cases dataInside <;> cases receiptInside <;> decide

theorem nestedRecovery {α : Type} (f g : α → α) (a : α)
    (outerCommit savepoint innerRollback dataInside receiptInside : Bool) :
    (let written := survives outerCommit savepoint innerRollback dataInside
     let recorded := survives outerCommit savepoint innerRollback receiptInside
     let result := recover f g a written recorded
     result.value = onceResult f g a written ∧ result.applications = 1) ↔
    ¬ (outerCommit = true ∧ savepoint = true ∧ innerRollback = true ∧
      dataInside ≠ receiptInside) := by
  simp only [receiptExact, ← splitExact]
  exact Classical.not_not.symm

-- When placement agrees, changing the nesting option can still change
-- whether the operation runs before or after an intervening writer.
theorem moveAcross {α : Type} (f g : α → α) (a : α) :
    (recover f g a (survives true false true true) (survives true false true true)).value =
      (recover f g a (survives true true true true) (survives true true true true)).value ↔
      g (f a) = f (g a) := by
  rfl

#print axioms nestedRecovery
#print axioms moveAcross

-- Each list names the rollback boundaries enclosing a write.
-- Joined blocks add no boundary. Numeric ids identify occurrences.
def retained (rollback : Nat → Bool) (path : List Nat) :=
  !path.any rollback

theorem domains (data receipt : List Nat) :
    (∀ rollback, retained rollback data = retained rollback receipt) ↔
      ∀ i, i ∈ data ↔ i ∈ receipt := by
  constructor
  · intro h i
    have single := h (fun j => j == i)
    unfold retained at single
    have eq := congrArg Bool.not single
    simp only [Bool.not_not] at eq
    have test := Bool.eq_iff_iff.mp eq
    simpa [List.any_eq_true] using test
  · intro h rollback
    unfold retained
    apply congrArg Bool.not
    apply Bool.eq_iff_iff.mpr
    rw [List.any_eq_true, List.any_eq_true]
    simp only [h]

theorem allRollbacks {α : Type} (f g : α → α) (a : α) (data receipt : List Nat) :
    (∀ rb, let w := retained rb data
           let r := recover f g a w (retained rb receipt)
           r.value = onceResult f g a w ∧ r.applications = 1) ↔
      ∀ i, i ∈ data ↔ i ∈ receipt := by
  simp only [receiptExact, domains]

#print axioms allRollbacks

-- A shared rollback path alone cannot imply co-execution.
inductive Gap where
  | normal | earlyReturn | earlyNext | earlyBreak | rollback | caughtInside | caughtOutside | escapes
  deriving DecidableEq

def firstKept (outerCommit separate : Bool) (gap : Gap) :=
  outerCommit && gap != .escapes &&
    !(separate && (gap == .rollback || gap == .caughtOutside))

def pairAtExit (outerCommit separate dataFirst : Bool) (gap : Gap) :=
  let first := firstKept outerCommit separate gap
  let second := first && gap == .normal
  if dataFirst then (first, second) else (second, first)

theorem exitRecovery {α : Type} (f g : α → α) (a : α)
    (outerCommit separate dataFirst : Bool) (gap : Gap) :
    (let p := pairAtExit outerCommit separate dataFirst gap
     let r := recover f g a p.1 p.2
     r.value = onceResult f g a p.1 ∧ r.applications = 1) ↔
    (firstKept outerCommit separate gap = false ∨ gap = .normal) := by
  simp only [receiptExact]
  cases dataFirst <;> cases gap <;> simp [pairAtExit]

#print axioms exitRecovery

-- For one control path, quantify over all possible rollback assignments.
-- An unreachable pair imposes no constraint on its rollback boundaries.
theorem guardedDomains (hitsData hitsReceipt : Bool) (data receipt : List Nat) :
    (∀ rb, (hitsData && retained rb data) = (hitsReceipt && retained rb receipt)) ↔
      hitsData = hitsReceipt ∧
      (hitsData = true → ∀ i, i ∈ data ↔ i ∈ receipt) := by
  constructor
  · intro h
    have eq := h (fun _ => false)
    have off (xs : List Nat) : xs.any (fun _ => false) = false := by
      induction xs <;> simp_all only [List.any_nil, List.any_cons, Bool.false_or]
    simp [retained, off] at eq
    refine ⟨eq, fun hit => (domains data receipt).mp ?_⟩
    simpa [hit, eq.symm.trans hit] using h
  · rintro ⟨rfl, same⟩ rb
    cases hitsData with
    | false => rfl
    | true => rw [(domains data receipt).mpr (same rfl) rb]

theorem guardedRecovery {α : Type} (f g : α → α) (a : α)
    (hitsData hitsReceipt : Bool) (data receipt : List Nat) :
    (∀ rb, let w := hitsData && retained rb data
           let r := recover f g a w (hitsReceipt && retained rb receipt)
           r.value = onceResult f g a w ∧ r.applications = 1) ↔
      hitsData = hitsReceipt ∧
      (hitsData = true → ∀ i, i ∈ data ↔ i ∈ receipt) := by
  simp only [receiptExact, guardedDomains]

#print axioms guardedRecovery
end Sigfactory.ReceiptClaim
