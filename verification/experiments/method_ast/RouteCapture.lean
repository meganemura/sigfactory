import FinderCallback

namespace RouteCapture
open FinderCallback

inductive Shape where
  | missing | scalar | other
  deriving DecidableEq

def prefer : Shape → Shape → Shape
  | .missing, fallback => fallback
  | present, _ => present

def param (path queryArg body : Shape) := prefer path (prefer queryArg body)

theorem robust (path : Shape) :
    (∀ q b, param path q b = .scalar) ↔ path = .scalar := by
  constructor
  · intro h
    specialize h .other .other
    cases path <;> simp_all [param, prefer]
  · rintro rfl q b
    rfl

-- Unknown arguments get both possible slot states, including a non-record.
def step (id : Shape) : CallbackRoot.Step :=
  if id = .scalar then effect .find else .either .set (.either .clear .halt)

theorem safeEntry (path : Shape) :
    (∀ q b, CallbackRoot.initialized [step (param path q b)] = true) ↔ path = .scalar := by
  have exactShape (s : Shape) :
      CallbackRoot.initialized [step s] = true ↔ s = .scalar := by
    cases s <;> decide
  simp only [exactShape, robust]

#print axioms robust
#print axioms safeEntry
end RouteCapture
