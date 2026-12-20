import ConstructorPath

namespace Sigfactory.ConstructorSource

-- Abstract values at the two selected string columns. A missing projection
-- is distinct from SQL NULL. An exception is not a normal reader result.
inductive Cell where
  | missing | null | varchar (text : String)

inductive Value where
  | nil | string (text : String) | other

def nullable : Value → Prop
  | .nil | .string _ => True
  | .other => False

def read : Cell → Option Value
  | .missing => none
  | .null => some .nil
  | .varchar s => some (.string s)

-- Model only executions reaching the argument evaluation. The presence
-- test need not predict the result of a second current_user lookup.
def arguments (present : Bool) (github path : Cell) : Option (Value × Value) := do
  let username ← if present then read github else some (.string "<your name>")
  let docPath ← read path
  return (username, docPath)

theorem bounds (present : Bool) (github path : Cell) (pair : Value × Value)
    (normal : arguments present github path = some pair) :
    nullable pair.1 ∧ nullable pair.2 := by
  cases present <;> cases github <;> cases path <;>
    simp [arguments, read] at normal <;> subst pair <;> trivial

-- Exactness over the independent abstract columns, not a reachability
-- claim about rows or sessions in the deployed application.
theorem range (u d : Value) :
    (∃ present github path, arguments present github path = some (u, d)) ↔
      nullable u ∧ nullable d := by
  constructor
  · rintro ⟨p, g, r, h⟩
    exact bounds p g r _ h
  · intro h
    let cell : Value → Cell := fun v => match v with
      | .string s => .varchar s
      | _ => .null
    refine ⟨true, cell u, cell d, ?_⟩
    cases u <;> cases d <;> simp_all [nullable, arguments, cell, read]

end Sigfactory.ConstructorSource
