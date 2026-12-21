import KeywordReceiver
import ArgumentPrefix

namespace Sigfactory.KeywordArguments
open KeywordReceiver ArgumentPrefix WriteOrder

-- Keep the receiver decision distinct from the exit of argument evaluation.
-- Actions start after a successful read and can depend on the receiver.
def run (r : Result) (actions : Nat → List Action) : Boundary → Option Result
  | .proceed n => some (execute r (actions n))
  | _ => none

theorem insensitive (r : Result) (front : Nat → List Action) (b : Boundary) :
    (∀ left right : List Action,
      run r (fun n => front n ++ left) b = run r (fun n => front n ++ right) b) ↔
      ∀ n, b = .proceed n → (execute r (front n)).exit ≠ .normal := by
  cases b with
  | proceed n => simp [run, ArgumentPrefix.exact]
  | _ => simp [run]

-- Preserve the exact state and event prefix even if the remaining sends differ.
theorem sharedFailure {safe a b n} (sameRead : next safe a = next safe b)
    (started : next safe a = .proceed n) (r : Result) (front left right : List Action)
    (failed : (execute r front).exit ≠ .normal) :
    run r (fun _ => front ++ left) (next safe a) = some (execute r front) ∧
    run r (fun _ => front ++ right) (next safe b) = some (execute r front) := by
  rw [← sameRead, started]
  simp [run, cutoff r front _ failed]

#print axioms insensitive
#print axioms sharedFailure
end Sigfactory.KeywordArguments
