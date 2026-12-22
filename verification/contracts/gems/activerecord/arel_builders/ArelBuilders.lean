/- A variable that one method fills and others only clear, for every
   order of calls.

   arel_table and arel give their variable where it holds an object, and
   put a new one there where it does not. Every other write puts nil. So
   whatever reads and clears came before, a read gives an object the
   reader made (`read_is_made`). Ruby decodes the observations of one
   run. -/
namespace Sigfactory.ArelBuilders

/-- The variable: nil, or an object by its class and the count of objects made before it. -/
abbrev Kept := Option (String × Nat)

inductive Step where
  | read
  | clear
  deriving DecidableEq, Repr

/-- One step on the variable and the count of objects made so far. -/
def step (made : String) : Kept × Nat → Step → Kept × Nat
  | (_, n), .clear => (none, n)
  | (some kept, n), .read => (some kept, n)
  | (none, n), .read => (some (made, n), n + 1)

def run (made : String) (steps : List Step) : Kept × Nat := steps.foldl (step made) (none, 0)

/-- What the variable holds is an object the reader made, after any steps. -/
theorem kept_is_made (made : String) (steps : List Step) (start : Kept × Nat)
    (h : ∀ kept, start.1 = some kept → kept.1 = made) :
    ∀ kept, (steps.foldl (step made) start).1 = some kept → kept.1 = made := by
  induction steps generalizing start with
  | nil => simpa using h
  | cons s rest ih =>
    apply ih
    obtain ⟨value, n⟩ := start
    cases s <;> cases value <;> simp_all [step]

/-- A read gives an object, made by the reader. -/
theorem read_is_made (made : String) (steps : List Step) :
    ∃ kept, (run made (steps ++ [.read])).1 = some kept ∧ kept.1 = made := by
  have h := kept_is_made made (steps ++ [.read]) (none, 0) (by simp)
  have some_kept : ∃ kept, (run made (steps ++ [.read])).1 = some kept := by
    simp only [run, List.foldl_append, List.foldl_cons, List.foldl_nil]
    generalize List.foldl (step made) (none, 0) steps = state
    obtain ⟨value, n⟩ := state
    cases value <;> simp [step]
  obtain ⟨kept, hk⟩ := some_kept
  exact ⟨kept, hk, h kept hk⟩

/-- What the model gives for a read, a clear, and a read: both classes,
    and whether the second object is a new one. -/
def twice (made : String) : Option (String × String × Bool) :=
  match (run made [.read]).1, (run made [.read, .clear, .read]).1 with
  | some a, some b => some (a.1, b.1, a.2 != b.2)
  | _, _ => none

/-- What the conformance saw for each reader. -/
def agrees (seen : List (String × String × String × Bool)) : Bool :=
  !seen.isEmpty && seen.all (fun row => twice row.1 == some row.2)

end Sigfactory.ArelBuilders
