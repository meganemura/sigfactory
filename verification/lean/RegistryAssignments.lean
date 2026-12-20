import RegistryShape

namespace Withdrawal.RegistryShape

-- The parser supplies the canonical types accepted by individual writers.
-- Attribute order comes from Model. Associations and setters fill gaps only.
structure Assignments where
  types : List (String × String)
  associations : List (String × String)
  setters : List String

def fields (m : Model) (a : Assignments) : List (String × String) :=
  let base := (attributes m).map fun name =>
    let target := if name ∈ m.columns ++ m.virtuals then name else (m.aliases.lookup name).getD name
    (name, (a.types.lookup target).getD "untyped")
  (a.associations ++ a.setters.map (·, "untyped")).foldl
    (fun acc field => if (acc.lookup field.1).isSome then acc else acc ++ [field]) base

def assignmentArms (fs : List (String × String)) (ret : String) : List String :=
  let args := String.intercalate ", " (fs.map fun (n, t) => "?" ++ n ++ ": " ++ t)
  let tail := " -> " ++ ret
  let keywords := "(" ++ args ++ ")" ++ tail
  let record := "({ " ++ args ++ " } attributes)" ++ tail
  let hash := "(::Hash[::String, untyped] attributes)" ++ tail
  if fs.isEmpty then [keywords, hash] else [keywords, record, hash]

theorem arm_count (fs : List (String × String)) (ret : String) :
    (assignmentArms fs ret).length = if fs.isEmpty then 2 else 3 := by
  cases fs <;> simp [assignmentArms]

-- An edit cannot trade one arm for another, even with an identical return.
theorem complete_iff (fs : List (String × String)) (ret : String) (actual : List String) :
    actual = assignmentArms fs ret ↔
    ∀ i : Nat, actual[i]? = (assignmentArms fs ret)[i]? := by
  exact ⟨fun h _ => by rw [h], fun h => List.ext_getElem? h⟩

inductive Write where
  | update | updateBang | assign

def assignment (w : Write) (a : Assignments) : Rule :=
  let (name, ret) := match w with
    | .update => ("update", "bool?")
    | .updateBang => ("update!", "true?")
    | .assign => ("assign_attributes", "void")
  ⟨name, fun m => assignmentArms (fields m a) ret⟩

#guard assignmentArms [] "void" == ["() -> void", "(::Hash[::String, untyped] attributes) -> void"]
#guard fields ⟨"Item", ["id"], [], [("code", "id")]⟩
    ⟨[("id", "::Integer")], [("id", "bad"), ("user", "::User?")], ["user", "note"]⟩ ==
  [("id", "::Integer"), ("code", "::Integer"), ("user", "::User?"), ("note", "untyped")]

end Withdrawal.RegistryShape
