namespace Sigfactory.EqualityAssertions

inductive Result where
  | passed | raised | other
  deriving DecidableEq

-- The comparison may fail before assert runs. A completed call returns
-- the final assert's result, including when a test has replaced it.
def compare (comparison : Option Bool) (assertion : Bool → Result) : Result :=
  match comparison with
  | none => .raised
  | some value => assertion value

def original (ok : Bool) : Result := if ok then .passed else .raised

theorem normal (comparison : Option Bool)
    (returned : compare comparison original ≠ .raised) :
    compare comparison original = .passed := by
  cases comparison with
  | none => exact False.elim (returned rfl)
  | some value =>
    cases value with
    | false => exact False.elim (returned rfl)
    | true => rfl

def agrees (seen : List Result) : Bool :=
  decide (seen = [compare (some true) original, compare (some false) original,
    compare (some true) original, compare (some true) original,
    compare (some false) original, compare (some true) (fun _ => .other)])

theorem agrees_sound (seen : List Result) (h : agrees seen = true) :
    seen = [.passed, .raised, .passed, .passed, .raised, .other] := by
  exact of_decide_eq_true h

end Sigfactory.EqualityAssertions
