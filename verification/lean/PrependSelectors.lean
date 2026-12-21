import DefinitionEffects
namespace Sigfactory.PrependSelectors
open DefinitionEffects

-- The prefix added to lookup may contain multiple modules. Each
-- layer includes all local entries, including private and undef slots.
abbrev Layer := List String

def lookup (name : String) (prior : Option Nat) : List (Nat × Layer) → Option Nat
  | [] => prior
  | (id,entries) :: rest =>
    if entries.contains name then some id else lookup name prior rest

def cover (layers : List (Nat × Layer)) (names : List String) :=
  ∀ l ∈ layers, ∀ n ∈ l.2, n ∈ names

theorem preserved (layers names name prior)
    (bound : cover layers names)
    (away : DefinitionEffects.clear [⟨none,some names⟩] ["any"] name = true) :
    lookup name prior layers = prior := by
  have miss : name ∉ names := by
    simpa [DefinitionEffects.clear, hits, SelectorBound.allows] using away
  induction layers with
  | nil => rfl
  | cons l rest ih =>
    have absent : name ∉ l.2 := fun m => miss (bound l (by simp) name m)
    have tail : cover rest names := fun x m => bound x (by simp [m])
    simp [lookup, absent, ih tail]

-- A dependency introduced by the prepended module can win even
-- when the module's own method list does not mention the query.
example : lookup "a" (some 0) [(1,["b"]), (2,["a"])] = some 2 := by decide
#print axioms preserved
end Sigfactory.PrependSelectors
