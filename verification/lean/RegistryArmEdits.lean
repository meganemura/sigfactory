import RegistryAssignments

namespace Withdrawal.RegistryShape

theorem deletion_ne (before after : List String) (arm : String) :
    before ++ after ≠ before ++ [arm] ++ after := by
  intro h
  have hlen := congrArg List.length h
  simp [List.length_append] at hlen

theorem duplication_ne (before after : List String) (arm : String) :
    before ++ [arm, arm] ++ after ≠ before ++ [arm] ++ after := by
  intro h
  have hlen := congrArg List.length h
  simp [List.length_append] at hlen

theorem assignmentArms_deletion_ne (fs : List (String × String)) (ret : String)
    (before after : List String) (arm : String)
    (h : assignmentArms fs ret = before ++ [arm] ++ after) :
    before ++ after ≠ assignmentArms fs ret := by
  rw [h]
  exact deletion_ne before after arm

theorem assignmentArms_duplication_ne (fs : List (String × String)) (ret : String)
    (before after : List String) (arm : String)
    (h : assignmentArms fs ret = before ++ [arm] ++ after) :
    before ++ [arm, arm] ++ after ≠ assignmentArms fs ret := by
  rw [h]
  exact duplication_ne before after arm

-- Three-arm example with the record arm deleted.
#guard ["(?id: ::Integer) -> bool?",
        "(::Hash[::String, untyped] attributes) -> bool?"] !=
  assignmentArms [("id", "::Integer")] "bool?"

-- Three-arm example with an arm duplicated.
#guard ["(?id: ::Integer) -> bool?",
        "({ ?id: ::Integer } attributes) -> bool?",
        "({ ?id: ::Integer } attributes) -> bool?",
        "(::Hash[::String, untyped] attributes) -> bool?"] !=
  assignmentArms [("id", "::Integer")] "bool?"

-- Positive example for the empty-field two-arm case.
#guard assignmentArms [] "bool?" ==
  ["() -> bool?", "(::Hash[::String, untyped] attributes) -> bool?"]

end Withdrawal.RegistryShape
