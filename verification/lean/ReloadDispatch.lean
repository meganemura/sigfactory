import RelationFirst
import PartialLookup

namespace Sigfactory.ReloadDispatch
open Lookup PartialLookup RelationFirst

-- IDs 0 and 1 denote the reviewed relation and record versions respectively.
def run (chain : List Slot) (m : Nat) (db : Option Nat) (i o : List Read) :=
  match resolve chain with
  | some 0 => some (boundary (viaRelation m db) i o)
  | some 1 => some (boundary (viaRecord m db) i o)
  | _ => none

theorem linked (before after : List (Option Slot))
    (old : winner before = some 0) (new : winner after = some 1)
    (a b : List Slot) (ha : Fits before a) (hb : Fits after b)
    (m db i o) :
    run a m db i o = run b m db i o ↔
      (i ++ o).filter (differs m db) = [] := by
  simp only [run, PartialLookup.sound ha old, PartialLookup.sound hb new,
    Option.some.injEq, boundaryExact]

#guard winner [none, some (.body 0)] == none
#guard winner [some (.body 2), some (.body 1)] != some 1
#guard winner [some .miss, some (.body 1), none] == some 1
#print axioms linked
end Sigfactory.ReloadDispatch
