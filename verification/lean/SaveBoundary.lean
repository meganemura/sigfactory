namespace Sigfactory.SaveBoundary

-- Three snapshots for a persisted scalar with no external writers.
structure State (α : Type) where
  previous : α
  stored : α
  current : α

variable {α : Type} [DecidableEq α]

-- None means omitted. Explicit SQL NULL is some none for nullable α.
def accepts (constraint : Option α) (v : α) : Bool :=
  constraint.all (· == v)

def matchesPair (src dst : Option α) (a b : α) : Bool :=
  a != b && accepts src a && accepts dst b

def observe (src dst : Option α) (s : State α) : Bool × Bool :=
  (matchesPair src dst s.previous s.stored, matchesPair src dst s.stored s.current)

def save (s : State α) : State α := ⟨s.stored, s.current, s.current⟩

theorem transfer (src dst : Option α) (s : State α) :
    observe src dst (save s) = ((observe src dst s).2, false) := by
  simp [observe, save, matchesPair]

theorem assign (src dst : Option α) (s : State α) (v : α) :
    (observe src dst {s with current := v}).1 = (observe src dst s).1 := rfl

theorem extraSave (src dst : Option α) (s : State α) :
    observe src dst (save (save s)) ≠ observe src dst (save s) ↔
      s.stored ≠ s.current ∧ accepts src s.stored = true ∧ accepts dst s.current = true := by
  rw [transfer, transfer]
  simp [observe, matchesPair]

-- The additional save loses evidence until a later successful save or reload.
theorem afterWrite (src dst : Option α) (s : State α) (v : α) :
    observe src dst {save (save s) with current := v} ≠
      observe src dst {save s with current := v} ↔
        (observe src dst s).2 = true := by
  simp [observe, save, matchesPair, and_assoc]

omit [DecidableEq α] in
theorem converge (s : State α) (v : α) :
    save {save (save s) with current := v} = save {save s with current := v} := rfl

#print axioms extraSave
#print axioms afterWrite

-- One enrolled instance, two successful saves and one commit notification.
-- A final in-memory assignment need not itself be persisted.
def trace (src dst : Option α) (s : State α) (next tail : α) : List (Bool × Bool) :=
  let first := save s
  let second := { first with current := next }
  let last := save second
  [observe src dst s, observe src dst first, observe src dst second,
   observe src dst last, observe src dst {last with current := tail}]

def firings (src dst : Option α) (s : State α) (next tail : α) : Nat × Nat :=
  let t := trace src dst s next tail
  (([t[1]!.1, t[3]!.1].count true), [t[4]!.1].count true)

theorem phaseDiff (src dst : Option α) (s : State α) (next tail : α) :
    (firings src dst s next tail).1 ≠ (firings src dst s next tail).2 ↔
      (observe src dst s).2 = true := by
  have h (x y : Bool) : [x, y].count true ≠ [y].count true ↔ x = true := by
    cases x <;> cases y <;> decide
  exact h (matchesPair src dst s.stored s.current) (matchesPair src dst s.current next)

theorem commitView (src dst : Option α) (s : State α) (next tail : α) :
    (trace src dst s next tail)[4]! =
      (matchesPair src dst s.current next, matchesPair src dst next tail) := rfl

#print axioms phaseDiff
#print axioms commitView
end Sigfactory.SaveBoundary
