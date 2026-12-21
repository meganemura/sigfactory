import RaiseBoundary
namespace Sigfactory.EachWrapper
open RaiseBoundary ControllerRenders

variable {K : Type}

-- Stable finite array. none means a rescued attempt, not a nil return.
def trace (eq : K → K → Bool) (attempt : K → Option Value) :
    List K → List (Sum Bool Value)
  | [] => []
  | k :: ks =>
    (match attempt k with
     | some v => Sum.inr v
     | none => Sum.inl (eq k (ks.getLast?.getD k))) :: trace eq attempt ks

theorem exhaustion (eq : K → K → Bool) (attempt : K → Option Value)
    (xs : List K) (refl : ∀ k, xs.getLast? = some k → attempt k = none → eq k k = true) :
    loop (trace eq attempt xs) = .exhausted ↔ xs = [] := by
  induction xs with
  | nil => simp [trace, loop]
  | cons k ks ih =>
    cases h : attempt k with
    | some v => simp [trace, h, loop]
    | none =>
      cases ks with
      | nil => simp [trace, h, loop, refl k (by simp) h]
      | cons x xs =>
        have tail := ih (by simpa using refl)
        cases g : eq k ((x :: xs).getLast?.getD k) <;>
          simp only [trace, h, g, loop, List.cons_ne_nil] at * <;> simp_all

-- Transform only ordinary block completion. A nonlocal return bypasses it.
def wrap (onDone : Exit) : Exit → Exit
  | .exhausted => onDone
  | other => other

theorem edit (eq : K → K → Bool) (attempt : K → Option Value)
    (xs : List K) (refl : ∀ k, xs.getLast? = some k → attempt k = none → eq k k = true) (a b : Exit) :
    wrap a (loop (trace eq attempt xs)) ≠ wrap b (loop (trace eq attempt xs)) ↔
      xs = [] ∧ a ≠ b := by
  rw [← exhaustion eq attempt xs refl]
  cases loop (trace eq attempt xs) <;> simp [wrap]

#print axioms exhaustion
#print axioms edit
end Sigfactory.EachWrapper
