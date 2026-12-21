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
end Sigfactory.RelationFirst
