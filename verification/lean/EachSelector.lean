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
end Sigfactory.EachSelector
