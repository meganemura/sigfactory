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

-- Two snapshots at a fixed retained key. Generation names one insertion.
structure Version where
  generation : Nat
  marker : Nat
  deriving DecidableEq

def guardedRead (expected : Nat) (slot : Option Version) :=
  slot.filter (fun v => v.generation == expected)

theorem guardedExact (expected slot v) :
    guardedRead expected slot = some v ↔ slot = some v ∧ v.generation = expected := by
  cases slot with
  | none => simp [guardedRead]
  | some x => by_cases h : x.generation = expected <;> simp [guardedRead] <;> grind

-- Even an initially correct existence check needs a stability premise.
theorem checkThenReload (expected : Nat) (before after : Option Version) :
    (before.isSome = true → ∃ v, after = some v ∧ v.generation = expected) ↔
      (before.isSome = false ∨ (guardedRead expected after).isSome = true) := by
  simp only [← guardedExact, ← Option.isSome_iff_exists]
  cases before <;> simp

-- Neither SQL presence nor the reloaded payload identifies an insertion.
theorem insufficient (classify : Bool → Option Nat → Bool) (marker : Nat) :
    ∃ slot : Option Version, classify true (slot.map Version.marker) ≠
      (guardedRead 1 slot).isSome ∧ slot.isSome = true := by
  cases h : classify true (some marker) with
  | false => exact ⟨some ⟨1,marker⟩, by simp [guardedRead, h], rfl⟩
  | true => exact ⟨some ⟨2,marker⟩, by simp [guardedRead, h], rfl⟩

theorem retainedKey (key : Nat) :
    let s := identityAfter key (level true) false true
    s.key = some key ∧ s.persisted = true ∧ s.row = false := by
  simp [identityAfter, level, restores]

#print axioms guardedExact
#print axioms checkThenReload
#print axioms insufficient
#print axioms retainedKey

-- One UPDATE at a fixed key. The result counts matched rows, including
-- assignments of the existing marker. No triggers or extra effects.
structure WriteResult where
  count : Nat
  stored : Option Version
  deriving DecidableEq

def writeAt (expected : Option Nat) (marker : Nat) (slot : Option Version) : WriteResult :=
  let matched := match expected with
    | none => slot
    | some generation => guardedRead generation slot
  match matched with
  | none => ⟨0, slot⟩
  | some row => ⟨1, some {row with marker}⟩

theorem matchedExact (g m slot) :
    (writeAt (some g) m slot).count = 1 ↔
      ∃ v, slot = some v ∧ v.generation = g := by
  simp only [← guardedExact]
  unfold writeAt
  cases h : guardedRead g slot <;> simp [h]

theorem protectsReplacement (g m) (v : Version) (other : v.generation ≠ g) :
    writeAt (some g) m (some v) = ⟨0, some v⟩ := by
  have miss : guardedRead g (some v) = none := by
    cases h : guardedRead g (some v) with
    | none => rfl
    | some w =>
      obtain ⟨eq, hit⟩ := (guardedExact _ _ _).mp h
      grind
  simp [writeAt, miss]

theorem writeDiff (g m slot) :
    writeAt none m slot ≠ writeAt (some g) m slot ↔
      ∃ v, slot = some v ∧ v.generation ≠ g := by
  cases slot with
  | none => simp [writeAt, guardedRead]
  | some v =>
    by_cases h : v.generation = g
    · have hit := (guardedExact g (some v) v).mpr ⟨rfl,h⟩
      simp [writeAt, hit, h]
    · rw [protectsReplacement _ _ _ h]
      simp [writeAt, h]

theorem storageDiff (g m slot) :
    (writeAt none m slot).stored ≠ (writeAt (some g) m slot).stored ↔
      ∃ v, slot = some v ∧ v.generation ≠ g ∧ v.marker ≠ m := by
  cases slot with
  | none => simp [writeAt, guardedRead]
  | some v =>
    by_cases h : v.generation = g
    · have hit := (guardedExact g (some v) v).mpr ⟨rfl,h⟩
      simp [writeAt, hit, h]
    · rw [protectsReplacement _ _ _ h]
      cases v
      simp [writeAt] at *
      grind

#print axioms matchedExact
#print axioms writeDiff
#print axioms storageDiff

-- READ COMMITTED, one original row and a delete + fresh insert. A
-- statement already waiting on the deleted tuple cannot target the
-- replacement inserted after its snapshot. This scheduling rule is trusted.
inductive Timing where
  | beforeSnapshot | duringWait | cancelled

def scheduled (t : Timing) (guard : Bool) (old fresh : Version) (m : Nat) :=
  let expected := if guard then some old.generation else none
  match t with
  | .beforeSnapshot => writeAt expected m (some fresh)
  | .duringWait => (⟨0, some fresh⟩ : WriteResult)
  | .cancelled => writeAt expected m (some old)

theorem scheduledDiff (t : Timing) (old fresh : Version) (m : Nat) (distinct : fresh.generation ≠ old.generation) :
    scheduled t false old fresh m ≠ scheduled t true old fresh m ↔ t = .beforeSnapshot := by
  cases t <;> simp [scheduled, writeDiff, distinct]

#print axioms scheduledDiff
end Sigfactory.RollbackObject
