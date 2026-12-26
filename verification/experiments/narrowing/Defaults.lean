-- A decision about omitted arguments, conditional on complete call coverage.
-- The Ruby parser, binding rules and RBS interpretation are outside the model.
namespace LiteralDefaults

inductive Shape where
  | emptyArray | emptyHash | regexp
  deriving DecidableEq

inductive Value where
  | array (items : List Nat)
  | hash (pairs : List (Nat × Nat))
  | regexp (pattern : String)
  | other (tag : Nat)

def holds : Shape → Value → Prop
  | .emptyArray, .array _ => True
  | .emptyHash, .hash _ => True
  | .regexp, .regexp _ => True
  | _, _ => False

inductive Omitted : Shape → Value → Prop where
  | array : Omitted .emptyArray (.array [])
  | hash : Omitted .emptyHash (.hash [])
  | regexp (s : String) : Omitted .regexp (.regexp s)

theorem default_sound {shape : Shape} {value : Value}
    (h : Omitted shape value) : holds shape value := by
  cases h <;> trivial

-- Every value reaching the binding must be the literal default or a supplied
-- argument admitted by the existing call analysis. This says nothing about
-- a later reassignment or the classes of the elements of a collection.
theorem binding_sound {shape : Shape} {actual supplied : Value → Prop}
    (covered : ∀ v, actual v → Omitted shape v ∨ supplied v) :
    ∀ v, actual v → holds shape v ∨ supplied v := by
  intro v hv
  exact (covered v hv).imp default_sound id

theorem no_coverage_no_claim :
    ¬ (∀ v, holds .emptyArray v ∨ holds .emptyHash v ∨ holds .regexp v) := by
  intro h
  simpa [holds] using h (.other 0)
end LiteralDefaults
