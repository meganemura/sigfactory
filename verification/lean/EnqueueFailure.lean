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
end Sigfactory.EnqueueFailure
