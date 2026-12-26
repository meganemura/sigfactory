/-!
A String check on a wire value. If the check succeeds, the value is a
string. The model uses the same JSON algebra as `Wire.lean` and does
not parse text.

This is the check START.md names: a line such as a type test makes a
type true from there on. It settles only a place that already runs
that test.
-/

namespace WireAlgebra

inductive Wire where
  | null
  | bool (b : Bool)
  | int (n : Int)
  | str (s : String)
  | arr
  | obj
  | file
  deriving Repr, BEq, DecidableEq

def isString : Wire → Bool
  | .str _ => true
  | _ => false

/-- The value kept after `value if value.is_a?(String)`. -/
def keepIfString (v : Wire) : Option Wire :=
  if isString v then some v else none

theorem keepIfString_is_str (v : Wire) (s : String)
    (h : keepIfString v = some (.str s)) : isString v = true := by
  simp [keepIfString] at h
  cases v <;> simp [isString] at h ⊢

theorem keepIfString_rejects_int (n : Int) :
    keepIfString (.int n) = none := by
  simp [keepIfString, isString]

theorem keepIfString_keeps_str (s : String) :
    keepIfString (.str s) = some (.str s) := by
  simp [keepIfString, isString]

#print axioms keepIfString_is_str
#print axioms keepIfString_rejects_int
#print axioms keepIfString_keeps_str

end WireAlgebra
