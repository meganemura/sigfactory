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
end Sigfactory.SaveBoundary
