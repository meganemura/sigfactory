import MemoWrites

namespace MemoAttributes
open MemoWrites MemoConstructor MemoResult

-- Attribute and field names are interned together after stripping one @.
def writes (names : List Nat) (field : Nat) : List Write :=
  if names.contains field then [.cached, .foreign] else [.cached]

theorem noAlias (names : List Nat) (field : Nat) :
    closed (writes names field) = true ↔ field ∉ names := by
  by_cases h : field ∈ names <;> simp [writes, closed, h]

theorem outcome (m : Nat) (names : List Nat) (field : Nat) :
    (∀ v, Reach m (writes names field) v → ∀ id, tag (memo m id v) = .named m) ↔
      field ∉ names := by
  rw [← MemoWrites.exact m (writes names field) (by unfold writes; split <;> simp)]
  exact noAlias names field

#print axioms outcome
end MemoAttributes
