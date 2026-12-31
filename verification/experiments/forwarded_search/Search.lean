import Fold

namespace ForwardedSearch
open ArrayPredicate

-- Each node carries the outcome of yielding to the original block.
inductive Forest where
  | empty
  | node (step : Step) (children siblings : Forest)

def preorder : Forest → List Step
  | .empty => []
  | .node step children siblings => step :: (preorder children ++ preorder siblings)

-- A miss resumes the enclosing search. A break bypasses every pending
-- sibling, even when the value carried out of the call is false or nil.
def search : Forest → (Value × Nat) → Value × Nat
  | .empty, resume => resume
  | .node (.escape v) _ _, _ => (v, 1)
  | .node (.give v) children siblings, resume =>
    if truth v then (.yes, 1)
    else
      let rest := search children (search siblings resume)
      (rest.1, rest.2 + 1)

theorem flatten (f : Forest) (tail : List Step) :
    search f (run true tail) = run true (preorder f ++ tail) := by
  induction f generalizing tail with
  | empty => simp [search, preorder]
  | node step children siblings ih isib =>
    cases step with
    | escape => simp [search, preorder, run]
    | give v =>
      cases h : truth v <;> simp [search, preorder, run, h, bit, isib, ih]

theorem exact_boolean (f : Forest) :
    boolean (search f (.no, 0)).1 ↔ safe true (preorder f) := by
  have h := flatten f []
  rw [List.append_nil] at h
  change search f (.no, 0) = _ at h
  rw [h, exact_result]

end ForwardedSearch
