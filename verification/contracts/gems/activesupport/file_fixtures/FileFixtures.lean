/- Only a test case whose missing-file branch cannot return gets the
   signature. Another host of the module can answer raise differently. -/
namespace Sigfactory.FileFixtures

inductive Result where
  | pathname | raised | other
  deriving DecidableEq

-- None stands for a failure during construction, including a failed join.
def lookup (made : Option Result) (present : Bool) (onMissing : Result) : Result :=
  match made with
  | none => .raised
  | some path => if present then path else onMissing

theorem normal (made : Option Result) (present : Bool) (onMissing : Result)
    (constructor : ∀ p, made = some p → p = .pathname)
    (kernel : onMissing = .raised)
    (returned : lookup made present onMissing ≠ .raised) :
    lookup made present onMissing = .pathname := by
  subst onMissing
  cases made with
  | none => exact False.elim (returned rfl)
  | some path =>
    cases present with
    | false => exact False.elim (returned rfl)
    | true => exact constructor path rfl

theorem another_host : lookup (some .pathname) false .other = .other := rfl

def agrees (seen : List Result) : Bool :=
  decide (seen = [lookup (some .pathname) true .raised, lookup (some .pathname) false .raised])

theorem agrees_sound (seen : List Result) (h : agrees seen = true) :
    seen = [.pathname, .raised] := by
  exact of_decide_eq_true h

end Sigfactory.FileFixtures
