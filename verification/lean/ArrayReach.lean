import ArrayDispatch
namespace Sigfactory.ArrayReach
open ArrayDispatch PartialLookup RaiseBoundary ControllerRenders

-- An index identifies a comparison occurrence including its right operand.
abbrev Step := Sum Nat Value

def visits (answer : Nat → Bool) : List Step → List Nat
  | [] => []
  | .inr _ :: _ => []
  | .inl i :: xs => i :: if answer i then [] else visits answer xs

def outcome (answer : Nat → Bool) (xs : List Step) :=
  loop (xs.map (Sum.map answer id))

def check (path : Nat → Path) (expected : Nat → Nat) (answer : Nat → Bool)
    (xs : List Step) :=
  (visits answer xs).all fun i => winner (path i) == some (expected i)

theorem exact (path expected answer xs) :
    check path expected answer xs = true ↔
      ∀ i ∈ visits answer xs, proves (path i) (expected i) := by
  simp [check, proves, exactWinner]

theorem stable (a b : Nat → Bool) (xs : List Step)
    (agree : ∀ i ∈ visits a xs, a i = b i) :
    visits a xs = visits b xs ∧ outcome a xs = outcome b xs := by
  induction xs with
  | nil => simp [visits, outcome, loop]
  | cons x xs ih =>
    rcases x with i | v
    · have h := agree i (by simp [visits])
      cases ha : a i with
      | true => simp [visits, outcome, loop, ha, ← h]
      | false =>
        have tail := ih (fun j hj => agree j (by simp [visits, ha, hj]))
        simpa [visits, outcome, loop, ← h, ha] using tail
    · simp [visits, outcome, loop]

#print axioms exact
#print axioms stable
end Sigfactory.ArrayReach
