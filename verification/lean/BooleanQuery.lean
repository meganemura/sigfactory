import PredicateOperand
namespace Sigfactory.BooleanQuery
open ControllerRenders PredicateOperand

-- A successful public getter returning a nullable Boolean.
def readValue : Option Bool → Value
  | none => .nil_
  | some false => .false_
  | some true => .other 0

def query : Option Bool → Bool
  | some true => true
  | _ => false

def evidence (v : Option Bool) : Evidence := .field (readValue (some (query v)))

theorem projects (v : Option Bool) :
    branch (evidence v) = branch (.field (readValue v)) := by
  cases v with
  | none => rfl
  | some b => cases b <;> rfl

theorem exact (a b : Option Bool) :
    branch (evidence a) = branch (evidence b) ↔
      (a = some true ↔ b = some true) := by
  have eq (v : Option Bool) : branch (evidence v) = some (decide (v = some true)) := by
    cases v with
    | none => rfl
    | some x => cases x <;> rfl
  simp [eq]

-- Other leaves can be represented separately by the general preserve theorem.
theorem preserveQueries (a b : Nat → Option Bool) (tree : PredicateTree.Expr)
    (v : Value) (xs : List Nat)
    (run : PredicateTree.eval (value ∘ (evidence ∘ a)) tree = some (v, xs))
    (same : ∀ i ∈ xs, a i = some true ↔ b i = some true) :
    ∃ w, PredicateTree.eval (value ∘ (evidence ∘ b)) tree = some (w, xs) ∧
      truthy w = truthy v := by
  apply PredicateOperand.preserve _ _ _ _ _ run
  intro i hi
  exact ((exact _ _).mpr (same i hi)).symm

example : readValue none ≠ readValue (some (query none)) := by decide
#print axioms projects
#print axioms exact
#print axioms preserveQueries
end Sigfactory.BooleanQuery
