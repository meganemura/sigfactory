namespace ConcernTrace

-- Source order only. A hole denotes a declaration, not a runtime effect.
abbrev Trace := List (Option Nat)

def splitTrace (xs : Trace) :=
  (xs.filterMap id, xs.count none)

def complete (xs : Trace) := (splitTrace xs).2 == 0

theorem exact (xs : Trace) :
    complete xs = true ↔ xs = (splitTrace xs).1.map some := by
  unfold complete splitTrace
  induction xs with
  | nil => simp
  | cons x xs ih =>
    cases x with
    | none => simp; cases xs.filterMap id <;> simp
    | some n => simpa [List.count_cons] using ih

def fill (f : List Nat) (xs : Trace) : List Nat :=
  xs.flatMap fun x => match x with
    | none => f
    | some n => [n]

theorem ambiguous (xs : Trace) (gap : complete xs = false) :
    fill [] xs ≠ fill [0] xs := by
  have size (ys : Trace) : (fill [0] ys).length = (fill [] ys).length + ys.count none := by
    induction ys with
    | nil => rfl
    | cons y ys ih =>
      cases y <;> simp [fill] at * <;> omega
  have h := size xs
  simp [complete, splitTrace] at gap
  intro eq
  rw [eq] at h
  omega

#print axioms exact
#print axioms ambiguous
end ConcernTrace
