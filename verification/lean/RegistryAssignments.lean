import RegistryShape

namespace Withdrawal.RegistryShape

-- The parser supplies the canonical types accepted by individual writers.
-- Attribute order comes from Model. Associations and setters fill gaps only.
structure Assignments where
  types : List (String × String)
  associations : List (String × String)
  setters : List String
  -- Ruby says whether the writer also takes a request's parameters: a
  -- signature declares ActionController::Parameters and the permitted
  -- parameters arm is on. Mass assignment takes permitted ones as a hash
  -- of their keys and raises on others, so the arm has no fields.
  permitted : Bool
  -- The names whose writer is not Rails' own: a def of the app or of a
  -- library may take another value than the column's type.
  reopened : List String

def fields (m : Model) (a : Assignments) : List (String × String) :=
  let base := (attributes m).map fun name =>
    let target := if name ∈ m.columns ++ m.virtuals then name else (m.aliases.lookup name).getD name
    (name, (a.types.lookup target).getD "untyped")
  let all := (a.associations ++ a.setters.map (·, "untyped")).foldl
    (fun acc field => if (acc.lookup field.1).isSome then acc else acc ++ [field]) base
  all.map fun (name, type) => (name, if name ∈ a.reopened then "untyped" else type)

-- Whatever the other facts say, a reopened name never keeps a type.
theorem reopened_untyped (m : Model) (a : Assignments) (field : String × String)
    (written : field ∈ fields m a) (own : field.1 ∈ a.reopened) : field.2 = "untyped" := by
  simp only [fields, List.mem_map] at written
  obtain ⟨source, _, rfl⟩ := written
  simp only at own ⊢
  exact if_pos own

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

-- The arm a writer gains last when it takes a request's parameters.
def permittedArm (permitted : Bool) (ret : String) : List String :=
  if permitted then ["(::ActionController::Parameters attributes) -> " ++ ret] else []

theorem permittedArm_length (permitted : Bool) (ret : String) :
    (permittedArm permitted ret).length = if permitted then 1 else 0 := by
  cases permitted <;> rfl

inductive Write where
  | update | updateBang | assign

def assignment (w : Write) (a : Assignments) : Rule :=
  let (name, ret) := match w with
    | .update => ("update", "bool?")
    | .updateBang => ("update!", "true?")
    | .assign => ("assign_attributes", "void")
  ⟨name, fun m => assignmentArms (fields m a) ret ++ permittedArm a.permitted ret⟩

#guard assignmentArms [] "void" == ["() -> void", "(::Hash[::String, untyped] attributes) -> void"]
#guard fields ⟨"Item", ["id"], [], [("code", "id")]⟩
    ⟨[("id", "::Integer")], [("id", "bad"), ("user", "::User?")], ["user", "note"], false, []⟩ ==
  [("id", "::Integer"), ("code", "::Integer"), ("user", "::User?"), ("note", "untyped")]
#guard fields ⟨"Item", ["id"], [], [("code", "id")]⟩
    ⟨[("id", "::Integer")], [("user", "::User?")], [], false, ["code", "user", "absent"]⟩ ==
  [("id", "::Integer"), ("code", "untyped"), ("user", "untyped")]

#guard (assignment .update ⟨[("id", "::Integer")], [], [], true, []⟩).overloads ⟨"Item", ["id"], [], []⟩ ==
  ["(?id: ::Integer) -> bool?", "({ ?id: ::Integer } attributes) -> bool?",
   "(::Hash[::String, untyped] attributes) -> bool?", "(::ActionController::Parameters attributes) -> bool?"]

end Withdrawal.RegistryShape
