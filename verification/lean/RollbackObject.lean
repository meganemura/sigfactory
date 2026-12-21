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
end Sigfactory.RollbackObject
