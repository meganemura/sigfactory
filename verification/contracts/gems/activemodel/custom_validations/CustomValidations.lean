/- What the checks of `validate :name` and `validate do ... end` do, for
   every list of checks.

   `validate` adds each check to the chain of the record's class. `valid?`
   clears the errors, runs the chain on the record, and gives
   `errors.empty?`. The chain drops what a check gives. A check that throws
   :abort ends the chain and adds nothing by that. Ruby decodes what one
   run saw. -/
namespace Sigfactory.CustomValidations

/-- How a check is written. -/
inductive Form where
  | method
  | block
  | blockWithParameter
  deriving DecidableEq

inductive Receiver where
  | record
  | other
  deriving DecidableEq

/-- The chain sends the method to the record, and runs a block with
    `instance_exec` on it, also one that takes the record. -/
def receiver : Form → Receiver
  | _ => .record

/-- A check: whether its conditions hold, whether it adds an error,
    whether it throws :abort, and whether it gives a true value. -/
structure Check where
  asked : Bool
  adds : Bool
  aborts : Bool
  gives : Bool
  deriving DecidableEq

/-- Whether an error was added, and how many checks ran. -/
def run : List Check → Bool × Nat
  | [] => (false, 0)
  | check :: rest =>
    if check.asked then
      if check.aborts then (check.adds, 1)
      else let (added, ran) := run rest; (check.adds || added, ran + 1)
    else run rest

def valid (checks : List Check) : Bool := !(run checks).1

/-- What a check gives decides nothing. -/
theorem the_value_is_dropped (checks : List Check) (value : Check → Bool) :
    run (checks.map fun check => { check with gives := value check }) = run checks := by
  induction checks with
  | nil => rfl
  | cons check rest ih => simp only [List.map_cons, run, ih]

/-- Where no check aborts, the record is valid exactly where no check that
    was asked added an error. -/
theorem valid_without_an_abort (checks : List Check) (h : ∀ check ∈ checks, check.aborts = false) :
    valid checks = checks.all fun check => !(check.asked && check.adds) := by
  induction checks with
  | nil => rfl
  | cons check rest ih =>
    have here := h check List.mem_cons_self
    have there := ih fun other member => h other (List.mem_cons_of_mem _ member)
    simp only [valid, run, List.all_cons, here] at there ⊢
    cases check.asked <;> cases check.adds <;> simp [there]

/-- A check that aborts and adds nothing leaves the record valid, whatever
    the checks behind it would add. -/
theorem an_abort_hides_the_rest (check : Check) (rest : List Check) (asked : check.asked = true) (aborts : check.aborts = true) (silent : check.adds = false) :
    valid (check :: rest) = true := by
  simp [valid, run, asked, aborts, silent]

/-- What the conformance saw of self, by the form of the check. -/
def runsOn (seen : List (Form × Receiver)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2 = receiver row.1)

theorem runs_on_the_record (seen : List (Form × Receiver)) (h : runsOn seen = true) : ∀ row ∈ seen, row.2 = .record := by
  simp only [runsOn, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

/-- What the conformance saw: the checks, whether the record was valid, and
    how many checks ran. -/
def agrees (seen : List (List Check × Bool × Nat)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = (valid row.1, (run row.1).2)))

theorem agrees_sound (seen : List (List Check × Bool × Nat)) (h : agrees seen = true) : ∀ row ∈ seen, row.2 = (valid row.1, (run row.1).2) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.CustomValidations
