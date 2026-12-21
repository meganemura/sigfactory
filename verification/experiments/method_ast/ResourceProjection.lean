import RouteFamily

namespace ResourceProjection
open RouteCapture

def covers (actions : List (List Shape)) : Bool :=
  !actions.isEmpty && actions.all RouteFamily.accepts

theorem criterion (actions : List (List Shape)) :
    covers actions = true ↔ actions ≠ [] ∧ ∀ paths ∈ actions,
      paths ≠ [] ∧ ∀ p ∈ paths, ∀ q b,
        CallbackRoot.initialized [step (param p q b)] = true := by
  simp [covers, List.all_eq_true, RouteFamily.exact]

example : covers [[.scalar], []] = false := by decide
example : covers [[.scalar], [.scalar, .other]] = false := by decide
#print axioms criterion
end ResourceProjection
