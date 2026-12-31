import Fold

namespace ArrayPredicate

inductive Visit {α : Type} (stop : Bool) (step : α → Step × List α) :
    List α → List Step → Value → Prop where
  | done : Visit stop step [] [] (bit (!stop))
  | escape {x xs v ys} : step x = (.escape v, ys) →
      Visit stop step (x :: xs) [.escape v] v
  | halt {x xs v ys} : step x = (.give v, ys) → truth v = stop →
      Visit stop step (x :: xs) [.give v] (bit stop)
  | advance {x xs v ys trace result} : step x = (.give v, ys) → truth v ≠ stop →
      Visit stop step (xs ++ ys) trace result →
      Visit stop step (x :: xs) (.give v :: trace) result

theorem replay {α : Type} {stop : Bool} {step : α → Step × List α}
    {xs trace result} (h : Visit stop step xs trace result) :
    run stop trace = (result, trace.length) := by
  induction h with
  | done => rfl
  | escape => rfl
  | halt _ t => simp [run, t]
  | advance _ t _ ih => simp [run, t, ih]

theorem queue_safe {α : Type} {stop : Bool} {step : α → Step × List α}
    {xs trace result} (h : Visit stop step xs trace result) :
    boolean result ↔ safe stop trace := by
  have eq := exact_result stop trace
  rw [replay h] at eq
  exact eq

end ArrayPredicate
