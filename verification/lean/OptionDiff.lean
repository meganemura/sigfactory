import Lean
namespace Sigfactory.OptionDiff

structure Row where
  label : String
  value : String
  deriving Lean.FromJson

def visible (xs : List Row) := xs.map Row.label
def values (xs : List Row) := xs.map Row.value

def check (xs ys : List Row) :=
  !xs.isEmpty && visible xs == visible ys &&
    (values xs).all (fun v => !(values ys).contains v)

theorem observers (xs ys) (ok : check xs ys = true) :
    visible xs = visible ys ∧ values xs ≠ values ys ∧
    ∀ selected ∈ values xs, selected ∉ values ys := by
  simp [check, List.all_eq_true] at ok
  obtain ⟨⟨ne, labels⟩, different⟩ := ok
  refine ⟨labels, ?_, different⟩
  intro eq
  cases xs with
  | nil => contradiction
  | cons x rest =>
    have mem : x.value ∈ values (x :: rest) := by simp [values]
    exact different x.value mem (eq ▸ mem)
end Sigfactory.OptionDiff

open Lean Sigfactory.OptionDiff
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected observation pair")
  let bytes ← IO.FS.readFile file
  let .ok [xs, ys] := Json.parse bytes >>= (fromJson? (α := List (List Row)))
    | throw (IO.userError "invalid pair")
  unless check xs ys do throw (IO.userError "no disjoint-value witness")
  IO.println s!"labels preserved, submitted values disjoint ({xs.length} rows)"
