namespace Sigfactory.EnqueueFailure

inductive Outcome where
  | ok | refused | raised
  deriving DecidableEq

-- A failure can be reported after the external queue accepted the job.
structure Attempt where
  outcome : Outcome
  accepted : Bool

structure Observation where
  returns : List Bool
  attempts : Nat
  queued : Nat
  raised : Bool
  persisted : Bool
  deriving DecidableEq

def count (a : Attempt) := if a.accepted then 1 else 0

-- Caller retries once on false. Unhandled exceptions exit the transaction.
def immediate (a b : Attempt) : Observation :=
  match a.outcome with
  | .ok => ⟨[true], 1, count a, false, true⟩
  | .raised => ⟨[], 1, count a, true, false⟩
  | .refused =>
    let queued := count a + count b
    match b.outcome with
    | .ok => ⟨[false,true], 2, queued, false, true⟩
    | .refused => ⟨[false,false], 2, queued, false, true⟩
    | .raised => ⟨[false], 2, queued, true, false⟩

def deferred (a : Attempt) : Observation :=
  ⟨[true], 1, count a, decide (a.outcome = .raised), true⟩

theorem preserved (a b : Attempt) :
    immediate a b = deferred a ↔ a.outcome = .ok := by
  cases a with | mk x _ => cases b with | mk y _ => cases x <;> cases y <;> simp [immediate, deferred]

theorem queueDiff (a b : Attempt) :
    (immediate a b).queued ≠ (deferred a).queued ↔
      a.outcome = .refused ∧ b.accepted = true := by
  cases a with | mk x _ => cases b with | mk y z =>
    cases x <;> cases y <;> cases z <;> simp [immediate, deferred, count]

theorem persistenceDiff (a b : Attempt) :
    (immediate a b).persisted ≠ (deferred a).persisted ↔
      a.outcome = .raised ∨ (a.outcome = .refused ∧ b.outcome = .raised) := by
  cases a with | mk x _ => cases b with | mk y _ =>
    cases x <;> cases y <;> simp [immediate, deferred]

theorem duplicate (a b : Attempt) :
    (immediate a b).queued = 2 ↔
      a.outcome = .refused ∧ a.accepted = true ∧ b.accepted = true := by
  cases a with | mk x w => cases b with | mk y z =>
    cases x <;> cases y <;> cases w <;> cases z <;> decide

#print axioms preserved
#print axioms queueDiff
#print axioms persistenceDiff
#print axioms duplicate

-- Retry the entire transaction only on an escaping adapter exception.
-- Exhaustion means no further attempts. Each transaction inserts a fresh row.
structure Totals where
  rows : Nat
  queued : Nat
  attempts : Nat
  exceptions : Nat
  deriving DecidableEq

def restart (later : Bool) : List Attempt → Totals
  | [] => ⟨0,0,0,0⟩
  | a :: tail =>
    if a.outcome = .raised then
      let t := restart later tail
      ⟨t.rows + (if later then 1 else 0), count a + t.queued, 1 + t.attempts, 1 + t.exceptions⟩
    else ⟨1, count a, 1, 0⟩

theorem accounting (xs : List Attempt) :
    restart true xs =
      { restart false xs with rows := (restart false xs).rows + (restart false xs).exceptions } := by
  induction xs with
  | nil => rfl
  | cons a tail ih =>
    by_cases h : a.outcome = .raised
    · simp [restart, h, ih, Nat.add_comm, Nat.add_left_comm]
    · simp [restart, h]

theorem bounds (xs : List Attempt) :
    (restart false xs).rows ≤ 1 ∧
    (restart true xs).rows = (restart true xs).attempts ∧
    (restart true xs).queued ≤ (restart true xs).attempts := by
  induction xs with
  | nil => decide
  | cons a tail ih =>
    have ha : count a ≤ 1 := by unfold count; split <;> decide
    by_cases h : a.outcome = .raised <;> simp [restart, h] <;> omega

theorem sameTotals (xs : List Attempt) :
    restart true xs = restart false xs ↔ (restart false xs).exceptions = 0 := by
  rw [accounting]
  cases restart false xs
  simp

#print axioms accounting
#print axioms bounds
#print axioms sameTotals

-- Sequential transactions with a unique request key, initially absent.
-- Only a newly inserted row schedules a job. A retry after a committed
-- insert observes the existing key and skips both actions.
def keyed (later : Bool) (xs : List Attempt) :=
  restart later (if later then xs.take 1 else xs)

theorem keyedBound (later xs) : (keyed later xs).rows ≤ 1 := by
  cases later with
  | false => exact (bounds xs).1
  | true =>
    cases xs with
    | nil => decide
    | cons a tail => by_cases h : a.outcome = .raised <;> simp [keyed, restart, h]

-- An exception before acceptance, then a successful retry.
private def recovered : List Attempt := [⟨.raised,false⟩, ⟨.ok,true⟩]
#guard decide (restart true recovered = ⟨2,1,2,1⟩)
#guard decide (keyed true recovered = ⟨1,0,1,1⟩)
#guard decide (keyed false [⟨.raised,true⟩, ⟨.ok,true⟩] = ⟨1,2,2,1⟩)
#print axioms keyedBound
end Sigfactory.EnqueueFailure
