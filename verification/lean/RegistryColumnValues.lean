import RegistryColumn
import RegistryAssignments

namespace Withdrawal.RegistryShape

-- Models `Signatures.column_values` in `lib/sigfactory/signatures.rb`.
def columnValueFields (m : Model) (types : List (String × String)) (touch : Bool) : List (String × String) :=
  let base := (columnNames m).map fun name =>
    let target := if name ∈ m.columns then name else (m.aliases.lookup name).getD name
    (name, (types.lookup target).getD "untyped")
  if touch then
    if (base.lookup "touch").isSome then
      base.map fun (n, t) => if n == "touch" then (n, "untyped") else (n, t)
    else
      base ++ [("touch", "untyped")]
  else
    base

def updateColumns (types : List (String × String)) (touch : Bool) : Rule :=
  ⟨"update_columns", fun m => assignmentArms (columnValueFields m types touch) "bool"⟩

theorem updateColumns_arm_count (m : Model) (types : List (String × String)) (touch : Bool) :
    ((updateColumns types touch).overloads m).length =
      if (columnValueFields m types touch).isEmpty then 2 else 3 := by
  simp [updateColumns, arm_count]

-- Real alias uses the canonical column type; virtuals and shadowing aliases are excluded.
#guard columnValueFields ⟨"Item", ["id", "code"], ["temp"],
    [("public_code", "code"), ("fake", "temp"), ("id", "code")]⟩
    [("id", "::Integer"), ("code", "::String"), ("temp", "::String")] false ==
  [("id", "::Integer"), ("code", "::String"), ("public_code", "::String")]

-- Virtual alias is excluded.
#guard columnValueFields ⟨"Item", ["id"], ["temp"], [("fake", "temp")]⟩
    [("id", "::Integer"), ("temp", "::String")] false ==
  [("id", "::Integer")]

-- Empty fields produce two arms when touch is disabled.
#guard (updateColumns [("id", "::Integer")] false).overloads ⟨"Empty", [], ["temp"], [("fake", "temp")]⟩ ==
  ["() -> bool", "(::Hash[::String, untyped] attributes) -> bool"]

-- Touch enabled appends ("touch", "untyped") when absent (three arms).
#guard (updateColumns [("id", "::Integer")] true).overloads ⟨"Item", ["id"], [], []⟩ ==
  ["(?id: ::Integer, ?touch: untyped) -> bool",
   "({ ?id: ::Integer, ?touch: untyped } attributes) -> bool",
   "(::Hash[::String, untyped] attributes) -> bool"]

-- Touch enabled replaces an existing touch type in place.
#guard columnValueFields ⟨"Item", ["id", "touch"], [], []⟩
    [("id", "::Integer"), ("touch", "::Time?")] true ==
  [("id", "::Integer"), ("touch", "untyped")]

-- Touch disabled preserves any existing touch type.
#guard columnValueFields ⟨"Item", ["id", "touch"], [], []⟩
    [("id", "::Integer"), ("touch", "::Time?")] false ==
  [("id", "::Integer"), ("touch", "::Time?")]

-- Incorrect duplicate touch is rejected.
#guard columnValueFields ⟨"Item", ["id", "touch"], [], []⟩
    [("id", "::Integer"), ("touch", "::Time?")] true !=
  [("id", "::Integer"), ("touch", "::Time?"), ("touch", "untyped")]

-- An override in the middle must keep its position, as in Ruby Hash.
#guard columnValueFields ⟨"Item", ["touch", "id"], [], []⟩
    [("touch", "::Time?"), ("id", "::Integer")] true ==
  [("touch", "untyped"), ("id", "::Integer")]

end Withdrawal.RegistryShape
