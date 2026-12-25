import Promises
/-
  Questions to verification/promises/Promises.lean: can its premise be met by
  a program with an empty list, and which programs does it speak about
  without a word that they are not the ones a reader thinks of.
-/
open Sigfactory.Promises Sigfactory.Promises.Shop

/-- The premise is met by the circle, and the theorem speaks of a run there. -/
theorem premise_met : ordered (start (.made admin)) = true ∧ leaks (start (.made admin)) lines = [] := by decide

theorem admin_is_fine : AllKeep (start (.made admin)) lines [.entered 1 0 admin, .entered 10 1 admin] :=
  closed_is_true premise_met.1 premise_met.2 a_circle_closes.2

/-- `desk.notify(desk.third)`, where `third` has the def 2 in the table, a
    line that says User, and no body in the program. -/
def bodyless : Program :=
  { program (.call 1 (.made desk) (some [notify]) (.call 2 (.made desk) (some [5]) (.made desk))) with
    answers := [(desk, notify, 0), (desk, log, 1), (desk, 5, 2)] }

def said : Promises := { lines with gives := fun d => if d = 2 then some [user] else none }

/-- Nothing is listed: the line of `third` is taken, and no place says so. -/
theorem nothing_listed : ordered bodyless = true ∧ leaks bodyless said = [] := by decide

/-- The inner call can only be cut, so what comes after it is in no run. -/
theorem stuck {w' t out} (h : Run bodyless bodyless.world ⟨desk, []⟩ (.call 2 (.made desk) (some [5]) (.made desk)) t w' out) :
    out = none := by
  cases h with
  | cut => rfl
  | receiverStop => rfl
  | argStop => rfl
  | call r a al ans b _ =>
    cases r; cases a
    simp [allowed] at al; subst al
    simp [Program.world, bodyless, program, notify, log] at ans; subst ans
    simp [bodyless, program] at b
  | elsewhere r a al no =>
    cases r; cases a
    simp [allowed] at al; subst al
    exact absurd (by simp [Program.world, bodyless, program]) (no 2)

/-- Unread code leaves the locals as they were: behind it, the argument is
    still what it was, in every run. In Ruby `eval("user = 1")` and a
    `rescue` write one (locals.rb). -/
def after_eval : Program :=
  { program (.call 1 (.made desk) (some [notify]) (.made user)) with
    bodies := [.seq (.unread 3) (.call 10 .self (some [log]) (.var 0)), .made user] }

theorem no_place_for_a_local : ordered after_eval = true ∧
    leaks after_eval lines = [.defines 3, .arg 3 0, .arg 3 1] := by decide

#print axioms stuck
