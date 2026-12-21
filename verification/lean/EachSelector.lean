import ArrayWrites
import YieldSource
import CallerInventory

namespace Sigfactory.EachSelector
open CallerInventory SelectorBound PartialLookup

-- None abstracts any non-symbol. Only a positive, exact Symbol test
-- permits passing the payload to a selector-sensitive operation.
abbrev Value := Option String

def names (xs : List Value) := xs.filterMap id

theorem guarded (initial : List Value) (snapshots : List (List Value))
    (stable : ∀ xs ∈ snapshots, names xs ⊆ names initial)
    (name : String) (visit : some name ∈ YieldSource.scan 0 snapshots) :
    name ∈ names initial := by
  have bound := YieldSource.scan_safe
    (fun x : Value => ∀ s, x = some s → s ∈ names initial) 0 snapshots
  apply bound _ _ visit name rfl
  intro xs mem x inList s eq
  exact stable xs mem (List.mem_filterMap.mpr ⟨x, inList, eq⟩)

theorem dispatch (initial : List Value) (snapshots : List (List Value))
    (stable : ∀ xs ∈ snapshots, names xs ⊆ names initial)
    (name : String) (visit : some name ∈ YieldSource.scan 0 snapshots)
    (ws finalName pin snapshot actual)
    (writes : Run ws name finalName) (fit : Fits snapshot actual) :
    possible pin ⟨ws.foldl update (some (names initial)), none, snapshot⟩ finalName := by
  apply finalPossible _ _ name _ _ _ _ _ writes fit
  simpa [allows] using guarded initial snapshots stable name visit

-- A later append violates the initial bound despite a literal receiver.
#guard names (YieldSource.scan 0 [[none], [none, some "new"]]) == ["new"]
#guard names [none, some "first", none, some "first"] == ["first", "first"]
#print axioms dispatch

-- A tag names a specific symbol, not merely its Ruby class.
def allowed (decode : Nat → Value) (initial : List Nat) (tag : Nat) :=
  match decode tag with
  | none => true
  | some s => (names (initial.map decode)).contains s

theorem initialAllowed (decode : Nat → Value) (initial : List Nat) :
    initial.all (allowed decode initial) = true := by
  apply List.all_eq_true.mpr
  intro tag h
  unfold allowed
  cases eq : decode tag with
  | none => rfl
  | some s =>
    apply List.contains_iff_mem.mpr
    exact List.mem_filterMap.mpr ⟨decode tag, List.mem_map.mpr ⟨tag, h, rfl⟩, eq⟩

theorem checkedDispatch (decode : Nat → Value) (initial : List Nat) (id events)
    (ok : ArrayWrites.check (allowed decode initial) id initial events = true)
    (reads : List (List Nat))
    (covered : ∀ xs ∈ reads, xs ∈ ArrayWrites.snapshots id initial events)
    (tag name) (visit : tag ∈ YieldSource.scan 0 reads) (symbol : decode tag = some name)
    (ws finalName pin snapshot actual)
    (writes : Run ws name finalName) (fit : Fits snapshot actual) :
    possible pin ⟨ws.foldl update (some (names (initial.map decode))), none, snapshot⟩ finalName := by
  have bound := ArrayWrites.reads_safe _ _ _ _ (initialAllowed decode initial) ok reads covered tag visit
  apply finalPossible _ _ name _ _ _ _ _ writes fit
  simpa [allowed, symbol, allows] using bound

#print axioms checkedDispatch

-- An optional group of non-symbol pushes can run before iteration.
-- Standard Array#push returns the receiver, so escaping return values
-- require separate evidence that no other writes occur.
theorem nonSymbolPush (decode : Nat → Value) (initial : List Nat) (id : Nat)
    (events : List ArrayWrites.Event)
    (only : ∀ e ∈ events, ∃ t, e.2 = .push t ∧ decode t = none) :
    ArrayWrites.check (allowed decode initial) id initial events = true := by
  suffices ∀ xs, ArrayWrites.check (allowed decode initial) id xs events = true from this initial
  induction events with
  | nil => intro xs; rfl
  | cons e es ih =>
    intro xs
    obtain ⟨t, hop, tag⟩ := only e (by simp)
    have tail := ih (fun x h => only x (List.mem_cons_of_mem _ h))
    simp [ArrayWrites.check, hop, ArrayWrites.permitted, allowed, tag, tail]

theorem framed (decode : Nat → Value) (initial : List Nat) (id events)
    (only : ∀ e ∈ events, ∃ t, e.2 = ArrayWrites.Op.push t ∧ decode t = none)
    (reads : List (List Nat))
    (covered : ∀ xs ∈ reads, xs ∈ ArrayWrites.snapshots id initial events)
    (tag name) (visit : tag ∈ YieldSource.scan 0 reads) (symbol : decode tag = some name)
    (ws finalName pin snapshot actual)
    (writes : Run ws name finalName) (fit : Fits snapshot actual) :
    possible pin ⟨ws.foldl update (some (names (initial.map decode))), none, snapshot⟩ finalName :=
  checkedDispatch decode initial id events (nonSymbolPush _ _ _ _ only)
    reads covered tag name visit symbol ws finalName pin snapshot actual writes fit

#print axioms framed

-- Restricted to exact Array receivers and Symbol/Hash elements.
-- A conditional push counts as required unless its branch is ruled out.
inductive Dependency where
  | iterate | append | symbolTest | hashTest
  deriving DecidableEq

def required (mayPush : Bool) : List Dependency :=
  [.iterate, .symbolTest, .hashTest] ++ if mayPush then [.append] else []

abbrev Pins := Dependency → Nat
abbrev Observations := Dependency → SendLookup.Snapshot

def validated (mayPush : Bool) (pins : Pins) (seen : Observations) :=
  (required mayPush).all fun d => winner (seen d) == some (pins d)

def Standard (mayPush : Bool) (pins : Pins) (seen : Observations) :=
  ∀ d ∈ required mayPush, ∀ actual, Fits (seen d) actual →
    Lookup.resolve actual = some (pins d)

theorem validatedExact (mayPush pins seen) :
    validated mayPush pins seen = true ↔ Standard mayPush pins seen := by
  simp only [validated, Standard, List.all_eq_true, beq_iff_eq, exactWinner]

-- Invalidating a proof requires only a possible competing resolution.
theorem stale (mayPush pins seen) :
    validated mayPush pins seen = false ↔
      ∃ d ∈ required mayPush, ∃ actual, Fits (seen d) actual ∧
        Lookup.resolve actual ≠ some (pins d) := by
  constructor
  · intro failed
    apply Classical.byContradiction
    intro absent
    have ok := (validatedExact mayPush pins seen).mpr fun d mem actual fit =>
      Classical.byContradiction fun ne => absent ⟨d, mem, actual, fit, ne⟩
    simp [ok] at failed
  · rintro ⟨d, mem, actual, fit, ne⟩
    cases h : validated mayPush pins seen with
    | false => rfl
    | true => exact (ne ((validatedExact _ _ _).mp h d mem actual fit)).elim

#print axioms validatedExact
#print axioms stale

-- Separate the primitive contracts from the proof that lookup selects
-- them. The test receiver is classified by actual tag, not test result.
theorem pinnedDispatch (mayPush pins seen) (valid : validated mayPush pins seen = true)
    (actual : Dependency → List Lookup.Slot)
    (fits : ∀ d ∈ required mayPush, Fits (seen d) (actual d))
    (decode : Nat → Value) (initial : List Nat) (id events)
    (pushes : (mayPush = true → Lookup.resolve (actual .append) = some (pins .append)) →
      ∀ e ∈ events, ∃ t, e.2 = ArrayWrites.Op.push t ∧ decode t = none)
    (reads : List (List Nat))
    (covered : ∀ xs ∈ reads, xs ∈ ArrayWrites.snapshots id initial events)
    (tag name)
    (iteration : Lookup.resolve (actual .iterate) = some (pins .iterate) →
      tag ∈ YieldSource.scan 0 reads)
    (test : ∀ d : Dependency, d = (if (decode tag).isSome then .symbolTest else .hashTest) →
      Lookup.resolve (actual d) = some (pins d) → decode tag = some name)
    (ws finalName pin snapshot chain)
    (writes : Run ws name finalName) (fit : Fits snapshot chain) :
    possible pin ⟨ws.foldl update (some (names (initial.map decode))), none, snapshot⟩ finalName := by
  have hit := fun d h => (validatedExact _ _ _).mp valid d h _ (fits d h)
  have only := pushes (fun h => hit .append (by simp [required, h]))
  have visit := iteration (hit .iterate (by simp [required]))
  have symbol := test _ rfl (hit _ (by split <;> simp [required]))
  exact framed decode initial id events only reads covered tag name visit symbol ws finalName pin snapshot chain writes fit

#print axioms pinnedDispatch

-- Canonical row order makes duplicate, omitted and unexpected rows invalid.
structure Stamp where
  revision : Nat
  run : Nat
  site : Nat
  deriving DecidableEq

structure Observation where
  stamp : Stamp
  dep : Dependency
  slots : SendLookup.Snapshot

def lookupRows (rows : List Observation) (d : Dependency) : SendLookup.Snapshot :=
  match rows.filter (fun r => r.dep == d) with
  | [r] => r.slots
  | _ => []

def acceptRows (stamp : Stamp) (mayPush : Bool) (pins : Pins) (rows : List Observation) :=
  decide (rows.map Observation.dep = required mayPush) &&
    rows.all (fun r => r.stamp == stamp) &&
    validated mayPush pins (lookupRows rows)

theorem rowsExact (stamp mayPush pins rows) :
    acceptRows stamp mayPush pins rows = true ↔
      rows.map Observation.dep = required mayPush ∧
      (∀ r ∈ rows, r.stamp = stamp) ∧ Standard mayPush pins (lookupRows rows) := by
  simp only [acceptRows, Bool.and_eq_true_iff, decide_eq_true_eq,
    List.all_eq_true, beq_iff_eq, validatedExact, and_assoc]

#print axioms rowsExact

abbrev Key := Dependency × Nat
structure Sample where
  stamp : Stamp
  key : Key
  slots : SendLookup.Snapshot

def acceptContexts (s : Stamp) (push : Bool) (pins : Pins) (keys : List Key)
    (samples : List Sample) :=
  decide keys.Nodup && decide (samples.map Sample.key = keys) &&
  (required push).all (fun d => (keys.map Prod.fst).contains d) &&
  keys.all (fun k => (required push).contains k.1) &&
  samples.all (fun r => r.stamp == s && winner r.slots == some (pins r.key.1))

theorem contextsSound (s push pins keys samples)
    (ok : acceptContexts s push pins keys samples = true)
    (k : Key) (mem : k ∈ keys) :
    ∃ r ∈ samples, r.key = k ∧ r.stamp = s ∧
      ∀ actual, Fits r.slots actual → Lookup.resolve actual = some (pins k.1) := by
  simp only [acceptContexts, Bool.and_eq_true_iff, decide_eq_true_eq,
    List.all_eq_true, beq_iff_eq, exactWinner] at ok
  rw [← ok.1.1.1.2] at mem
  obtain ⟨r, hr, rfl⟩ := List.mem_map.mp mem
  exact ⟨r, hr, rfl, ok.2 r hr⟩

#print axioms contextsSound

theorem contextDispatch (s push pins keys samples)
    (ok : acceptContexts s push pins keys samples = true)
    (k : Key) (mem : k ∈ keys) (actual)
    (recorded : ∀ r ∈ samples, r.key = k → Fits r.slots actual) :
    Lookup.resolve actual = some (pins k.1) := by
  obtain ⟨r, hr, eq, _, hit⟩ := contextsSound _ _ _ _ _ ok k mem
  exact hit actual (recorded r hr eq)

#print axioms contextDispatch
end Sigfactory.EachSelector
