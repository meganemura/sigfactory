import Lean
namespace Sigfactory.OptionCast

structure Row where
  oldLabel : String
  newLabel : String
  oldValue : String
  newValue : String
  oldSelected : List String
  newSelected : List String
  oldCast : String
  newCast : String
  oldSql : String
  newSql : String
  deriving Lean.FromJson

def check (r : Row) :=
  r.oldLabel == r.newLabel && r.oldValue != r.newValue &&
  r.oldSelected == [r.oldValue] && r.newSelected == [] &&
  r.oldCast == r.newCast && r.oldSql == r.newSql

-- Conditional on a client submitting the first option when none is marked.
def fallback (first r : Row) :=
  if r.newSelected.isEmpty then first.newSql else r.newSql

theorem split (first r : Row) (ok : check r = true) :
    r.oldLabel = r.newLabel ∧ r.oldValue ≠ r.newValue ∧
    r.oldSelected ≠ r.newSelected ∧ r.oldCast = r.newCast ∧ r.oldSql = r.newSql ∧
    (fallback first r ≠ r.oldSql ↔ first.newSql ≠ r.oldSql) := by
  simp [check] at ok
  obtain ⟨⟨⟨⟨⟨label, value⟩, old⟩, fresh⟩, cast⟩, sql⟩ := ok
  simp [fallback, fresh, old, label, value, cast, sql]

end Sigfactory.OptionCast

open Lean Sigfactory.OptionCast

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected observation file")
  let raw ← IO.FS.readFile path
  let .ok rows := Json.parse raw >>= (fromJson? (α := List Row))
    | throw (IO.userError "invalid observations")
  let first :: _ := rows | throw (IO.userError "empty observations")
  unless rows.all check do throw (IO.userError "rejected comparison")
  let changed := rows.filter fun r => fallback first r != r.oldSql
  IO.println s!"same choice preserved {rows.length}, conditional fallback changed {changed.length}"
