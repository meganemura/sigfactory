import RouteCapture

namespace RouteFamily
open RouteCapture

def accepts (paths : List Shape) : Bool :=
  !paths.isEmpty && paths.all (· == .scalar)

theorem exact (paths : List Shape) :
    accepts paths = true ↔ paths ≠ [] ∧ ∀ p ∈ paths, ∀ q b,
      CallbackRoot.initialized [step (param p q b)] = true := by
  simp [accepts, List.all_eq_true, safeEntry]

theorem invalidated (prior : List Shape) (p : Shape) (bad : p ≠ .scalar) :
    accepts (prior ++ [p]) = false := by
  simp [accepts, List.all_append, bad]

#print axioms exact
#print axioms invalidated
end RouteFamily
