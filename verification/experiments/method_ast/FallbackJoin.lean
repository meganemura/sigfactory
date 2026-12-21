import Truthiness

namespace Truthiness
open Sigfactory

-- A fallback only needs to satisfy the postcondition on a miss.
theorem joinFinder (m : Nat) (rows : List Nat) (x : Value) (f : Unit → Value)
    (P : Value → Prop)
    (src : decode m (Flow.run false rows) = some x)
    (hit : ∀ id ∈ rows, P (.record m id))
    (miss : rows = [] → P (f ())) :
    P (orElse x f) := by
  rw [(fallback m rows f x src).2]
  cases rows with
  | nil => exact miss rfl
  | cons id rest =>
    simp [Flow.run, decode] at src
    subst x
    exact hit id (by simp)

theorem sameModel (m : Nat) (rows : List Nat) (x : Value) (f : Unit → Value)
    (src : decode m (Flow.run false rows) = some x)
    (ctor : rows = [] → ∃ id, f () = .record m id) :
    ∃ id, orElse x f = .record m id :=
  joinFinder m rows x f (fun v => ∃ id, v = .record m id) src
    (fun id _ => ⟨id, rfl⟩) ctor

example : orElse .nil (fun _ => .falseValue) = .falseValue := rfl
example : orElse (.record 1 2) (fun _ => .record 3 4) = .record 1 2 := rfl
#print axioms sameModel
end Truthiness

namespace Truthiness

-- A callee's normal-return summary can discharge the right arm.
-- The left arm need only satisfy P for values Ruby would keep.
theorem joinSummary (P Q : Value → Prop) (x : Value) (f : Unit → Value)
    (keep : truth x = true → P x)
    (summary : truth x = false → Q (f ()))
    (sub : ∀ v, Q v → P v) : P (orElse x f) := by
  unfold orElse
  split
  · exact keep ‹_›
  · exact sub _ (summary (by cases h : truth x <;> simp_all))

theorem textDefault (x : Value) (f : Unit → Value)
    (input : x = .nil ∨ ∃ s, x = .text s)
    (callee : ∃ s, f () = .text s) :
    ∃ s, orElse x f = .text s := by
  apply joinSummary (fun v => ∃ s, v = .text s) (fun v => ∃ s, v = .text s)
    x f _ (fun _ => callee) (fun _ h => h)
  intro h
  rcases input with rfl | hx
  · contradiction
  · exact hx

#print axioms textDefault
end Truthiness

namespace Truthiness

theorem positiveDefault (x y : Value) (ok : truth y = true) :
    truth (orElse x (fun _ => y)) = true := by
  unfold orElse
  split <;> assumption

example : truth (orElse .falseValue (fun _ => .number 0)) = true := by decide
example : truth (orElse .nil (fun _ => .falseValue)) = false := by decide

end Truthiness
