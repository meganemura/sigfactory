/- A file fixture returns the path it constructed, or raises.
   The directory and name need not describe an existing file. -/
namespace Sigfactory.FileFixtures

inductive Result where
  | pathname | raised | other
  deriving DecidableEq

-- None stands for a failure before the branch, including a failed join.
def lookup (made : Option Result) (present : Bool) : Result :=
  match made with
  | none => .raised
  | some path => if present then path else .raised

theorem normal (made : Option Result) (present : Bool)
    (constructor : ∀ p, made = some p → p = .pathname)
    (returned : lookup made present ≠ .raised) :
    lookup made present = .pathname := by
  cases made with
  | none => exact False.elim (returned rfl)
  | some path =>
    cases present with
    | false => exact False.elim (returned rfl)
    | true => exact constructor path rfl

def agrees (seen : List Result) : Bool :=
  decide (seen = [lookup (some .pathname) true, lookup (some .pathname) false])

theorem agrees_sound (seen : List Result) (h : agrees seen = true) :
    seen = [.pathname, .raised] := by
  exact of_decide_eq_true h

end Sigfactory.FileFixtures
