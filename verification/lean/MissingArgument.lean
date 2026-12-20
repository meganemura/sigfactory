namespace Sigfactory.MissingArgument

-- A bare identifier classified as a call by the Ruby parser. Receiver
-- and preceding arguments are evaluated before this read. Each flag
-- describes a lookup outcome before dispatch to the outer method.
structure Lookup where
  definedMethod : Bool
  generatedReader : Bool
  attributeMatch : Bool
  customFallback : Bool
  deriving DecidableEq

inductive Outcome where
  | earlierExit
  | missing (name : String)
  | dispatch (name : String)
  deriving DecidableEq

def evaluate (ready : Bool) (arg outer : String) (lookup : Lookup) : Outcome :=
  if !ready then .earlierExit
  else if lookup.definedMethod then .dispatch outer
  else if lookup.generatedReader then .dispatch outer
  else if lookup.attributeMatch then .dispatch outer
  else if lookup.customFallback then .dispatch outer
  else .missing arg

-- In this restricted fragment a successful lookup supplies a value.
-- The finding depends only on the unresolved branch.
theorem missing_iff (ready : Bool) (arg outer : String) (l : Lookup) :
    evaluate ready arg outer l = .missing arg ↔
      ready = true ∧ l.definedMethod = false ∧ l.generatedReader = false ∧
      l.attributeMatch = false ∧ l.customFallback = false := by
  cases l with
  | mk d g a f =>
    cases ready <;> cases d <;> cases g <;> cases a <;> cases f <;> simp [evaluate]

theorem before_dispatch (ready : Bool) (arg outer : String) (l : Lookup)
    (prefixDone : ready = true) (absent : l = ⟨false, false, false, false⟩) :
    evaluate ready arg outer l = .missing arg ∧
    ∀ name, evaluate ready arg outer l ≠ .dispatch name := by
  subst ready
  subst l
  exact ⟨rfl, fun _ h => by contradiction⟩

end Sigfactory.MissingArgument
