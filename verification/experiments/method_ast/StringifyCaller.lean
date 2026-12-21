import StringifyDelta

namespace StringifyCaller
open StringifyDelta

inductive Use where
  | isNil | blank | present | convert | negate | truth | value | keyword
  deriving DecidableEq

-- The observation stops at the argument boundary, before consumption.
def observe (blank : Text → Bool) (op : Use) (x : Text) : Sum Text Bool :=
  match op with
  | .isNil | .negate => .inr x.isNone
  | .truth => .inr x.isSome
  | .blank => .inr (blank x)
  | .present => .inr (!(blank x))
  | .convert => .inl (stringify x)
  | .value | .keyword => .inl x

def sensitive (op : Use) : Bool :=
  match op with
  | .blank | .present | .convert => false
  | _ => true

theorem delta (blank : Text → Bool) (law : blank none = blank (some ""))
    (op : Use) (x : Text) :
    observe blank op (stringify x) ≠ observe blank op x ↔
      x = none ∧ sensitive op = true := by
  rw [caller]
  cases op <;> simp [observe, sensitive, law, stringify]

theorem stable (blank : Text → Bool) (law : blank none = blank (some ""))
    (op : Use) (required : Bool) :
    (∀ c x, Columns.conforms (Columns.compile ⟨.string, some (!required)⟩) c →
      Columns.read c = some x → observe blank op (stringify x) = observe blank op x) ↔
      (required || !sensitive op) = true := by
  rw [uniform]
  cases required <;> cases op <;> simp [observe, sensitive, law, stringify]

#print axioms delta
#print axioms stable
end StringifyCaller
