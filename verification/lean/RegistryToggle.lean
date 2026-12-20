import RegistryShape

namespace Withdrawal.RegistryShape

def toggle : Rule :=
  ⟨"toggle", fun m => ["(" ++ domain m ++ " attribute) -> ::" ++ m.owner]⟩

def toggleBang : Rule :=
  ⟨"toggle!", fun m => ["(" ++ domain m ++ " attribute) -> bool?"]⟩

theorem toggle_exact (m : Model) (written : List (List String)) :
    written = [toggle.overloads m] ↔
    written = [["(" ++ domain m ++ " attribute) -> ::" ++ m.owner]] := by
  rfl

theorem toggleBang_exact (m : Model) (written : List (List String)) :
    written = [toggleBang.overloads m] ↔
    written = [["(" ++ domain m ++ " attribute) -> bool?"]] := by
  rfl

theorem toggle_and_bang_are_distinct (m : Model) :
    toggle.overloads m ≠ toggleBang.overloads m := by
  intro h
  have hhead := congrArg (fun xs : List String => xs.head?) h
  simp [toggle, toggleBang] at hhead
  have hchars := congrArg String.toList hhead
  simp [String.toList_append] at hchars

#guard toggle.overloads ⟨"Item", ["id"], ["temp"], [("code", "id")]⟩ ==
  ["(:id | :temp | :code | ::String attribute) -> ::Item"]
#guard toggleBang.overloads ⟨"Item", ["id"], ["temp"], [("code", "id")]⟩ ==
  ["(:id | :temp | :code | ::String attribute) -> bool?"]
#guard toggleBang.overloads ⟨"Item", ["id"], ["temp"], [("code", "id")]⟩ !=
  ["(:id | :temp | :code | ::String attribute) -> bool"]

end Withdrawal.RegistryShape
