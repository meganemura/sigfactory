import RegistryShape

namespace Withdrawal.RegistryShape

/-- Literal names accepted by methods that write directly to a database column.
    Aliases count only when they name a real column and do not shadow an
    existing column or virtual attribute. -/
def columnNames (m : Model) : List String :=
  m.columns ++ m.aliases.filterMap fun (name, target) =>
    if target ∈ m.columns ∧ name ∉ (m.columns ++ m.virtuals) then some name else none

def columnDomain (m : Model) : String :=
  let names := (columnNames m).map (":" ++ ·)
  String.intercalate " | " ((if names.isEmpty then ["bot"] else names) ++ ["::String"])

def incrementBang : Rule :=
  ⟨"increment!", fun m => ["(" ++ columnDomain m ++ " attribute, ?untyped by, ?touch: untyped) -> ::" ++ m.owner]⟩

def decrementBang : Rule :=
  ⟨"decrement!", fun m => ["(" ++ columnDomain m ++ " attribute, ?untyped by, ?touch: untyped) -> ::" ++ m.owner]⟩

def updateColumn (touch : Bool) : Rule :=
  ⟨"update_column", fun m =>
    ["(" ++ columnDomain m ++ " name, untyped value" ++ (if touch then ", ?touch: untyped" else "") ++ ") -> bool"]⟩

theorem column_alias_is_selected (m : Model) (name target : String)
    (targetColumn : target ∈ m.columns) (nameUnshadowed : name ∉ m.columns ++ m.virtuals)
    (alias : (name, target) ∈ m.aliases) : name ∈ columnNames m := by
  have nameUnshadowed' : name ∉ m.columns ∧ name ∉ m.virtuals := by
    simpa [List.mem_append] using nameUnshadowed
  simp only [columnNames, List.mem_append, List.mem_filterMap]
  right
  exact ⟨(name, target), alias, by simp [targetColumn, nameUnshadowed']⟩

theorem updateColumn_touch_changes_shape (m : Model) :
    (updateColumn true).overloads m ≠ (updateColumn false).overloads m := by
  intro h
  have hhead := congrArg (fun xs : List String => xs.head?) h
  simp [updateColumn] at hhead

#guard columnNames ⟨"Item", ["id", "code"], ["temp"],
    [("public_code", "code"), ("fake", "temp"), ("id", "code"), ("hidden", "missing")]⟩ ==
  ["id", "code", "public_code"]
#guard columnNames ⟨"Empty", [], ["temp"], [("fake", "temp"), ("missing", "absent")]⟩ == []
#guard incrementBang.overloads ⟨"Item", ["id"], [], []⟩ ==
  ["(:id | ::String attribute, ?untyped by, ?touch: untyped) -> ::Item"]
#guard (updateColumn true).overloads ⟨"Item", [], [], []⟩ ==
  ["(bot | ::String name, untyped value, ?touch: untyped) -> bool"]
#guard (updateColumn false).overloads ⟨"Item", [], [], []⟩ ==
  ["(bot | ::String name, untyped value) -> bool"]

end Withdrawal.RegistryShape
