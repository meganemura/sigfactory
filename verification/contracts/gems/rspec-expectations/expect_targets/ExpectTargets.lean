/- Model the two branches of ExpectationTarget.for after argument binding.
   A value equal by identity to UndefinedValue selects the omitted case. -/
namespace Sigfactory.ExpectTargets

inductive Outcome where
  | value | block | rejected
  deriving DecidableEq

def dispatch (sentinel hasBlock : Bool) : Outcome :=
  if sentinel then
    if hasBlock then .block else .rejected
  else if hasBlock then .rejected else .value

theorem value_if_returns (sentinel : Bool)
    (h : dispatch sentinel false ≠ .rejected) :
    dispatch sentinel false = .value := by
  cases sentinel <;> simp_all [dispatch]

theorem block_only : dispatch true true = .block := rfl

theorem both_if_returns (sentinel : Bool)
    (h : dispatch sentinel true ≠ .rejected) :
    dispatch sentinel true = .block := by
  cases sentinel <;> simp_all [dispatch]

def name : Outcome → String
  | .value => "RSpec::Expectations::ValueExpectationTarget"
  | .block => "RSpec::Expectations::BlockExpectationTarget"
  | .rejected => "ArgumentError"

def casesSeen := [dispatch false false, dispatch true true, dispatch true false, dispatch false true]

def agrees (observed : List String) : Bool := observed == casesSeen.map name

theorem agrees_sound (observed : List String) (h : agrees observed = true) :
    observed = casesSeen.map name := by
  simpa [agrees] using h

end Sigfactory.ExpectTargets
