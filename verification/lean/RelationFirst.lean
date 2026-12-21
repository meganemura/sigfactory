namespace Sigfactory.RelationFirst

-- One deterministic first row, no query cache. None models RecordNotFound
-- for first! and nil for first. Loaded collections retain even an empty result.
inductive Action where
  | reuse | load | reset | reload
  deriving DecidableEq

structure Observation where
  marker : Option Nat
  selects : Nat
  sameObject : Bool
  deriving DecidableEq

-- The offset memo is populated by the first successful first! call.
-- The marker of that retained instance may since have changed locally.
def second (loaded : Bool) (memo db : Option Nat) (action : Action) : Observation :=
  let reset := action == .reset || action == .reload
  let fetch := action == .reload || (action == .load && !loaded)
  let cached := if reset then none else memo
  let records := if fetch then db else memo
  let ready := fetch || (loaded && !reset)
  match cached with
  | some m => ⟨some m, if fetch then 1 else 0, true⟩
  | none => if ready then ⟨records, if fetch then 1 else 0, false⟩ else ⟨db,1,false⟩

theorem stale (loaded memo db action) :
    (second loaded memo db action).marker ≠ db ↔
    (action = .reuse ∨ action = .load) ∧
    (loaded = true ∨ memo.isSome = true) ∧ memo ≠ db := by
  cases action <;> cases loaded <;> cases memo <;> simp [second]

theorem alias (loaded memo db action) :
    (second loaded memo db action).sameObject = true ↔
    (action = .reuse ∨ action = .load) ∧ memo.isSome = true := by
  cases action <;> cases loaded <;> cases memo <;> simp [second]

theorem resetReload (loaded memo db) :
    second loaded memo db .reset = second loaded memo db .reload := by
  cases loaded <;> rfl

theorem selectInsufficient (m n : Nat) (diff : m ≠ n) :
    let result := second false (some m) (some n) .load
    result.selects = 1 ∧ result.marker ≠ some n := by
  simp [second, diff]

#print axioms stale
#print axioms alias
#print axioms resetReload
#print axioms selectInsufficient

-- After reset.first! the relation is unloaded, while reload.first! leaves
-- a loaded collection. A miss followed by an insert reveals the difference.
def third (reload : Bool) (db later : Option Nat) :=
  second reload db later .reuse

theorem thirdDiff (db later : Option Nat) :
    (third false db later).marker ≠ (third true db later).marker ↔
      db = none ∧ later.isSome = true := by
  cases db <;> cases later <;> simp [third, second]

#print axioms thirdDiff

-- Only completed writes between observations, with no intervening reads.
-- A receiver token denotes object identity, never relation SQL equality.
inductive Write where
  | updateAll | deleteAll | insertAll | createBang
  deriving DecidableEq

structure Event where
  receiver : Nat
  op : Write

def clears (reader : Nat) (e : Event) :=
  e.receiver == reader && e.op != .createBang

def afterWrites (reader : Nat) (loaded : Bool) (memo db : Option Nat)
    (events : List Event) : Observation :=
  match events with
  | [] => second loaded memo db .reuse
  | e :: rest =>
    if clears reader e then afterWrites reader false none db rest
    else afterWrites reader loaded memo db rest

theorem summarize (reader loaded memo db events) :
    afterWrites reader loaded memo db events =
    second loaded memo db (if events.any (clears reader) then .reset else .reuse) := by
  induction events generalizing loaded memo with
  | nil => rfl
  | cons e rest ih =>
    cases h : clears reader e <;> simp [afterWrites, h, ih]
    cases loaded <;> split <;> rfl

theorem staleAfter (reader loaded memo db events) :
    (afterWrites reader loaded memo db events).marker ≠ db ↔
    (∀ e ∈ events, clears reader e = false) ∧
      (loaded = true ∨ memo.isSome = true) ∧ memo ≠ db := by
  rw [summarize, stale]
  split <;> simp_all <;> grind

theorem receiverDiff (reader other : Nat) (ne : reader ≠ other) (op loaded memo db) :
    afterWrites reader loaded memo db [⟨reader,op⟩] ≠
      afterWrites reader loaded memo db [⟨other,op⟩] ↔
    op ≠ .createBang ∧ (loaded = true ∨ memo.isSome = true) := by
  cases op <;> cases loaded <;> cases memo <;>
    simp [afterWrites, clears, Ne.symm ne, second]

#print axioms staleAfter
#print axioms receiverDiff

-- A successful write of the same first row need not preserve first! success.
theorem createInsertMiss (reader : Nat) (loaded : Bool) (m : Nat) :
    (afterWrites reader loaded none (some m) [⟨reader,.createBang⟩]).marker = none ∧
    (afterWrites reader loaded none (some m) [⟨reader,.insertAll⟩]).marker = some m ↔
    loaded = true := by
  cases loaded <;> simp [afterWrites, clears, second]

#print axioms createInsertMiss

-- The same relation receives a resetting bulk operation. A statement
-- failure precedes reset. A transaction rollback does not rewind the memo.
inductive Phase where
  | failed | resetOnly | readFirst | loadedFirst

def afterUndo (loaded : Bool) (memo db transient : Option Nat) : Phase → Observation
  | .failed => afterWrites 0 loaded memo db []
  | .resetOnly => afterWrites 0 loaded memo db [⟨0,.updateAll⟩]
  | .readFirst => second false transient db .reuse
  | .loadedFirst => second true transient db .reuse

theorem failureDiff (loaded memo db transient) :
    afterUndo loaded memo db transient .failed ≠
      afterUndo loaded memo db transient .resetOnly ↔
    loaded = true ∨ memo.isSome = true := by
  cases loaded <;> cases memo <;> simp [afterUndo, afterWrites, clears, second]

theorem undoStale (loaded memo db transient phase) :
    (afterUndo loaded memo db transient phase).marker ≠ db ↔
      match phase with
      | .failed => (loaded = true ∨ memo.isSome = true) ∧ memo ≠ db
      | .resetOnly => False
      | .readFirst => transient.isSome = true ∧ transient ≠ db
      | .loadedFirst => transient ≠ db := by
  cases phase <;> simp [afterUndo, staleAfter, stale, clears]

theorem undoMiss (loaded memo db transient phase) :
    (afterUndo loaded memo db transient phase).marker = none ↔
      match phase with
      | .failed => memo = none ∧ (loaded = true ∨ db = none)
      | .resetOnly => db = none
      | .readFirst => transient = none ∧ db = none
      | .loadedFirst => transient = none := by
  cases phase <;> cases loaded <;> cases memo <;> cases transient <;>
    simp [afterUndo, afterWrites, clears, second]

#print axioms failureDiff
#print axioms undoStale
#print axioms undoMiss

-- A caller keeps the instance read inside a transaction. After rollback
-- the same key has either one restored row or no row. None at the
-- immediate observation denotes a rescued RecordNotFound.
structure Result where
  immediate : Option Nat
  retained : Nat
  nextRead : Option Nat
  sameKey : Bool
  sameInstance : Bool
  deriving DecidableEq

def viaRelation (m : Nat) (db : Option Nat) : Result :=
  let fresh := second false (some m) db .reset
  ⟨fresh.marker, m, fresh.marker, fresh.marker.isSome, fresh.sameObject⟩

def viaRecord (m : Nat) (db : Option Nat) : Result :=
  let kept := db.getD m
  let next := second false (some kept) db .reuse
  ⟨db, kept, next.marker, db.isSome, db.isSome⟩

inductive Read where
  | immediate | retained | nextRead | sameKey | sameInstance
  deriving DecidableEq

def project (r : Result) : Read → Option Nat
  | .immediate => r.immediate
  | .retained => some r.retained
  | .nextRead => r.nextRead
  | .sameKey => some r.sameKey.toNat
  | .sameInstance => some r.sameInstance.toNat

def differs (m : Nat) (db : Option Nat) : Read → Bool
  | .immediate | .sameKey => false
  | .retained => db.isSome && db != some m
  | .nextRead => db.isNone
  | .sameInstance => db.isSome

theorem exactDiff (m db k) :
    project (viaRelation m db) k ≠ project (viaRecord m db) k ↔ differs m db k = true := by
  cases db <;> cases k <;> simp [project, viaRelation, viaRecord, second, differs, ne_comm]

theorem safeReads (m db) (reads : List Read) :
    reads.map (project (viaRelation m db)) = reads.map (project (viaRecord m db)) ↔
    reads.filter (differs m db) = [] := by
  induction reads with
  | nil => simp
  | cons k ks ih =>
    have h := exactDiff m db k
    cases hd : differs m db k <;> simp [hd, ih] at * <;> grind

#print axioms exactDiff
#print axioms safeReads

-- Three representatives cover arbitrary non-null markers and absence.
def representative (m : Nat) : Option Nat → Option Nat
  | none => none
  | some n => some (if m = n then 0 else 1)

theorem classifyAll (m db reads) :
    List.filter (differs m db) reads =
    reads.filter (differs 0 (representative m db)) := by
  have eq : differs m db = differs 0 (representative m db) := by
    funext k
    cases db with
    | none => cases k <;> rfl
    | some n =>
      by_cases h : m = n
      · subst n
        cases k <;> simp [differs, representative]
      · cases k <;> simp [differs, representative, h]
        apply Bool.eq_iff_iff.mpr
        simp [Ne.symm h]
  rw [eq]

theorem callerEquivalent (reads : List Read) :
    (∀ m db, reads.map (project (viaRelation m db)) =
      reads.map (project (viaRecord m db))) ↔
    ∀ db ∈ [none, some 0, some 1], reads.filter (differs 0 db) = [] := by
  simp only [safeReads]
  constructor
  · exact fun h db _ => h 0 db
  · intro h m db
    rw [classifyAll]
    apply h
    cases db with
    | none => simp [representative]
    | some n => by_cases e : m = n <;> simp [representative, e]

#print axioms callerEquivalent

-- Caller returns the callee array followed by observations through aliases.
-- Stable state and read-only projections between these boundaries are required.
def boundary (r : Result) (inside outside : List Read) :=
  (inside.map (project r), outside.map (project r))

theorem boundaryExact (m db inside outside) :
    boundary (viaRelation m db) inside outside = boundary (viaRecord m db) inside outside ↔
    (inside ++ outside).filter (differs m db) = [] := by
  simp only [boundary, Prod.mk.injEq, safeReads, List.filter_append, List.append_eq_nil_iff]

theorem aliasOnly (m db) (inside outside : List Read)
    (same : inside.map (project (viaRelation m db)) = inside.map (project (viaRecord m db))) :
    boundary (viaRelation m db) inside outside ≠ boundary (viaRecord m db) inside outside ↔
      ∃ k ∈ outside, differs m db k = true := by
  simp [boundary, same, exactDiff]

#print axioms boundaryExact
#print axioms aliasOnly
end Sigfactory.RelationFirst
