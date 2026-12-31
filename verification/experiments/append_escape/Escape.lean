namespace AppendEscape

inductive Event (α : Type) where
  | push (value : α) (publish : Bool)
  | via (value : α)
  | forget

open Event

/-- The observer retains at most one reference to the same accumulator. -/
def run {α} : Bool → List α → List (Event α) → List α
  | _, xs, [] => xs
  | held, xs, push v give :: rest => run (held || give) (xs ++ [v]) rest
  | held, xs, via v :: rest => run held (if held then xs ++ [v] else xs) rest
  | _, xs, forget :: rest => run false xs rest

/-- This check tracks the reference bit without building the array. -/
def needs {α} (P : α → Prop) : Bool → List (Event α) → Prop
  | _, [] => True
  | held, push v give :: rest => P v ∧ needs P (held || give) rest
  | held, via v :: rest => (held = true → P v) ∧ needs P held rest
  | _, forget :: rest => needs P false rest

theorem exact_check {α} (P : α → Prop) (held : Bool) (xs : List α)
    (events : List (Event α)) :
    (∀ x ∈ run held xs events, P x) ↔
      (∀ x ∈ xs, P x) ∧ needs P held events := by
  induction events generalizing held xs with
  | nil => simp [run, needs]
  | cons e rest ih =>
    cases e <;> cases held <;> simp [run, needs, ih, or_imp, forall_and, and_assoc]

theorem delayed {α} (P : α → Prop) (x y z : α) (bad : ¬ P z) :
    ¬ (∀ v ∈ run false [] [push x true, push y false, via z], P v) := by
  rw [exact_check]
  simp [needs, bad]

#print axioms exact_check
#print axioms delayed
end AppendEscape
