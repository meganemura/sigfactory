import SaveBoundary

namespace Sigfactory.RollbackObject

-- Non-null scalar, no defaults. None represents an absent row.
structure Snapshot where
  sql : Option Nat
  baseline : Option Nat
  current : Nat
  deriving DecidableEq

def dirty (s : Snapshot) := s.baseline != some s.current

def finish (prior : Option Nat) (written current : Nat) (undo restore : Bool) : Snapshot :=
  let after := SaveBoundary.save (⟨prior, prior, some written⟩ : SaveBoundary.State (Option Nat))
  ⟨if undo then prior else after.stored,
   if undo && restore then prior else after.stored, current⟩

theorem stale (prior written current undo restore) :
    let s := finish prior written current undo restore
    s.baseline ≠ s.sql ↔ undo = true ∧ restore = false ∧ prior ≠ some written := by
  cases undo <;> cases restore <;> simp [finish, SaveBoundary.save, ne_comm]

theorem cleanMismatch (prior written current undo restore) :
    let s := finish prior written current undo restore
    dirty s = false ∧ s.sql ≠ some current ↔
      undo = true ∧ restore = false ∧ prior ≠ some written ∧ written = current := by
  cases undo <;> cases restore <;> simp [dirty, finish, SaveBoundary.save] <;> grind

-- A partial update only writes attributes that Rails marks as changed.
def retry (s : Snapshot) := if dirty s then some s.current else s.sql

theorem retryMismatch (prior written current undo restore) :
    retry (finish prior written current undo restore) ≠ some current ↔
      undo = true ∧ restore = false ∧ prior ≠ some written ∧ written = current := by
  have h := cleanMismatch prior written current undo restore
  simp only at h
  rw [← h]
  unfold retry
  change ((if dirty (finish prior written current undo restore) then some current else
    (finish prior written current undo restore).sql) ≠ some current) ↔ _
  split <;> simp_all

#print axioms stale
#print axioms cleanMismatch
#print axioms retryMismatch

-- A fresh object enters with no ID. After a successful write, a rollback
-- restores its prior identity only at a full boundary or level <= 1.
def level (update : Bool) := if update then 2 else 1

def restores (full : Bool) (depth : Nat) := full || decide (depth ≤ 1)

structure Identity where
  row : Bool
  persisted : Bool
  key : Option Nat
  deriving DecidableEq

def identityAfter (key depth : Nat) (full undo : Bool) : Identity :=
  let retained := !(undo && restores full depth)
  ⟨!undo, retained, if retained then some key else none⟩

theorem phantom (key depth full undo) :
    let s := identityAfter key depth full undo
    s.persisted = true ∧ s.row = false ↔
      undo = true ∧ full = false ∧ 1 < depth := by
  cases full <;> cases undo <;> simp [identityAfter, restores]

-- Without optimistic locking or external writes, an update cannot recreate
-- a missing row. A fresh insert succeeds by hypothesis.
def presentAfterRetry (s : Identity) := !s.persisted || s.row

theorem missingAfterRetry (key update full undo) :
    presentAfterRetry (identityAfter key (level update) full undo) = false ↔
      undo = true ∧ full = false ∧ update = true := by
  cases update <;> cases full <;> cases undo <;> simp [presentAfterRetry, identityAfter, restores, level]

-- The scalar retry model presupposes an existing row or an insert path.
def retryWithIdentity (s : Identity) (attrs : Snapshot) :=
  if presentAfterRetry s then retry attrs else none

theorem agreesWhenPresent (s : Identity) (attrs : Snapshot)
    (ok : s.persisted = true → s.row = true) :
    retryWithIdentity s attrs = retry attrs := by
  simp [retryWithIdentity, presentAfterRetry, Bool.or_eq_true]
  grind

#print axioms phantom
#print axioms missingAfterRetry
#print axioms agreesWhenPresent

-- Compare the same fresh insert implemented with assignment + save! or
-- update!. Project away the actual allocated ID across independent runs.
def projection (s : Identity) := (s.row, s.persisted, s.key.isSome, presentAfterRetry s)

theorem replaceSave (a b : Nat) (full undo : Bool) :
    projection (identityAfter a (level false) full undo) ≠
    projection (identityAfter b (level true) full undo) ↔
      undo = true ∧ full = false := by
  cases full <;> cases undo <;>
    simp [projection, identityAfter, level, restores, presentAfterRetry]

#print axioms replaceSave
end Sigfactory.RollbackObject
