-- Ordered model facts come from Ruby. Only simple symbol names are in scope.
namespace Withdrawal.RegistryShape

structure Model where
  owner : String
  columns : List String
  virtuals : List String
  aliases : List (String × String)

def attributes (m : Model) : List String :=
  let names := m.columns ++ m.virtuals
  names ++ m.aliases.filterMap fun (name, target) =>
    if target ∈ names ∧ name ∉ names then some name else none

def domain (m : Model) : String :=
  let names := (attributes m).map (":" ++ ·)
  String.intercalate " | " ((if names.isEmpty then ["bot"] else names) ++ ["::String"])

structure Rule where
  name : String
  overloads : Model → List String

def increment : Rule :=
  ⟨"increment", fun m => ["(" ++ domain m ++ " attribute, ?untyped by) -> ::" ++ m.owner]⟩

theorem increment_exact (m : Model) (written : List (List String)) :
    written = [increment.overloads m] ↔
    written = [["(" ++ domain m ++ " attribute, ?untyped by) -> ::" ++ m.owner]] := by
  rfl

#guard increment.overloads ⟨"Item", ["id"], ["temp"], [("code", "id"), ("id", "temp"), ("x", "absent")]⟩ ==
  ["(:id | :temp | :code | ::String attribute, ?untyped by) -> ::Item"]

end Withdrawal.RegistryShape
