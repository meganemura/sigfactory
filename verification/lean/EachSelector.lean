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
end Sigfactory.EachSelector
