import GuardedLocal

namespace Sigfactory.GuardedFinder
open GuardedLocal

-- Shapes of a single ID argument. A singleton array is still a collection.
inductive Key where
  | integer | string | array
  deriving DecidableEq

inductive Result where
  | row | rows
  deriving DecidableEq

def lookup : Key → Result
  | .array => .rows
  | _ => .row

-- Keys overapproximate only normal executions reaching the fallback.
def accepts (keys : List Key) := keys.all fun k => decide (lookup k = .row)

theorem criterion (keys : List Key) :
    accepts keys = true ↔ Key.array ∉ keys := by
  simp only [accepts, List.all_eq_true, decide_eq_true_eq]
  constructor
  · intro h a
    have bad := h .array a
    contradiction
  · intro excluded k mem
    cases k with
    | array => exact False.elim (excluded mem)
    | integer | string => rfl

theorem guarded (keys : List Key) (ok : accepts keys = true)
    (g : Bool) (x : Option Result) (k : Key)
    (old : ∀ r, x = some r → r = .row)
    (reached : g = true → x = none → k ∈ keys) :
    ∀ r, read Option.isSome g x (some (lookup k)) = some r → r = .row := by
  cases g with
  | false => simpa [GuardedLocal.read] using old
  | true =>
    cases x with
    | some v => simpa [GuardedLocal.read] using old
    | none =>
      apply nullable true none (lookup k) (fun r => r = .row) old
      exact of_decide_eq_true (List.all_eq_true.mp ok k (reached rfl rfl))

example : read Option.isSome true none (some (lookup .array)) = some .rows := rfl
#print axioms criterion
#print axioms guarded
end Sigfactory.GuardedFinder
