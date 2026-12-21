import CallbackRoot
import Columns

namespace FinderCallback
open CallbackRoot

inductive Finder where
  | find | byKey | byKeyBang

inductive Result where
  | record | null | raised

def query (f : Finder) (hit : Bool) : Result :=
  if hit then .record else match f with
    | .byKey => .null
    | _ => .raised

-- On an exception the assignment does not execute. Under unhandled
-- propagation no successor enters the action.
def assign (prior : Bool) : Result → Bool × Bool
  | .record => (true, true)
  | .null => (true, false)
  | .raised => (false, prior)

def action (prior : Bool) (r : Result) : List Bool :=
  let (continues, value) := assign prior r
  if continues then [value] else []

def effect : Finder → Step
  | .byKey => .either .set .clear
  | _ => .either .set .halt

theorem exactCases (f : Finder) (prior : Bool) :
    outcomes (effect f) prior =
    action prior (query f true) ++ action prior (query f false) := by
  cases f <;> rfl

theorem onEntry (f : Finder) (prior value : Bool)
    (rows : List Columns.Row) (key : Option Nat)
    (enters : value ∈ action prior (query f (Columns.select rows key).isSome)) :
    value = true ↔ ∃ row, Columns.select rows key = some row := by
  cases f <;> cases h : Columns.select rows key <;>
    simp_all [action, query, assign]

theorem guaranteed (f : Finder) :
    initialized [effect f] = true ↔ f ≠ .byKey := by
  cases f <;> simp [initialized, effect, run, outcomes]

example : assign true (query .find false) = (false, true) := rfl
example : assign true (query .byKey false) = (true, false) := rfl

#print axioms exactCases
#print axioms onEntry
#print axioms guaranteed
end FinderCallback
