import Fold

namespace ArrayPredicate

def noneOf : List Step → Value × Nat
  | [] => (.yes, 0)
  | .escape v :: _ => (v, 1)
  | .give v :: xs =>
    if truth v then (.no, 1)
    else
      let tail := noneOf xs
      (tail.1, tail.2 + 1)

def negateOrdinary : Step → Step
  | .give v => .give (bit (!truth v))
  | .escape v => .escape v

theorem none_replay (xs : List Step) :
    noneOf xs = run false (xs.map negateOrdinary) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases x with
    | escape => rfl
    | give v => cases v <;> simp [noneOf, run, negateOrdinary, truth, bit, ih]

theorem none_exact (xs : List Step) :
    boolean (noneOf xs).1 ↔ safe true xs := by
  rw [← exact_result]
  induction xs with
  | nil => simp [boolean, noneOf, run, bit]
  | cons x xs ih =>
    cases x with
    | escape => rfl
    | give v => cases v <;> simp [noneOf, run, truth, bit, boolean] at ih ⊢ <;> exact ih

-- Negating the final result changes even a Boolean break.
example : (noneOf [.escape .yes]).1 ≠ bit (!truth (run true [.escape .yes]).1) := by
  simp [noneOf, run, truth, bit]

end ArrayPredicate
