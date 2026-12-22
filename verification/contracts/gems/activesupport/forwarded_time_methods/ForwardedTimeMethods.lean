/- Who answers a call on an ActiveSupport::TimeWithZone, for every
   application.

   A call with a receiver reaches the class's own public method. With none,
   Ruby calls `method_missing`, which sends the name to the Time of the
   zone's clock with `__send__`, so a private method of Time answers too,
   and a name the Time does not hold raises. The gem declares each public
   method of Time that the class does not define as a public one. So each
   declared name is answered by the Time (`declared_is_answered`), a call
   that raises is of a name that is not declared (`raises_undeclared`), and
   the one kind of answered name that is left out is a private method of
   Time (`left_out_is_private`). Ruby decodes the observations of one
   run. -/
namespace Sigfactory.ForwardedTimeMethods

/-- How Time holds a name: as a public method, as a private one, or not
    at all. -/
inductive Held where
  | shown
  | hidden
  | absent
  deriving DecidableEq, Repr

/-- Who answers a call: the zoned class, its Time, or no one. -/
inductive Answer where
  | own
  | time
  | none
  deriving DecidableEq, Repr

/-- The call of a name, where `zoned` says that the class has a public
    method of it. -/
def answer (zoned : Bool) (held : Held) : Answer :=
  if zoned then .own else if held = .absent then .none else .time

/-- Whether the gem declares the name. -/
def declared (zoned : Bool) (held : Held) : Bool := !zoned && decide (held = .shown)

section
variable {N : Type} (zoned : N → Bool) (held : N → Held)

theorem declared_is_answered (name : N) (h : declared (zoned name) (held name) = true) :
    answer (zoned name) (held name) = .time := by
  simp only [declared, Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq] at h
  simp [answer, h.1, h.2]

theorem raises_undeclared (name : N) (h : answer (zoned name) (held name) = .none) :
    declared (zoned name) (held name) = false := by
  cases hd : declared (zoned name) (held name)
  · rfl
  · rw [declared_is_answered zoned held name hd] at h; cases h

theorem left_out_is_private (name : N) (answered : answer (zoned name) (held name) = .time)
    (left : declared (zoned name) (held name) = false) : held name = .hidden := by
  cases hz : zoned name <;> cases hh : held name <;> simp_all [answer, declared]

end

/-- What the conformance saw: for each row, whether the class has the
    name, how Time holds it, and who answered; that each name the gem
    declares was sent to the Time; and that the class defines every other
    public name of Time. -/
def agrees (rows : List (Bool × Held × Answer)) (sent complete : Bool) : Bool :=
  !rows.isEmpty && rows.all (fun row => answer row.1 row.2.1 == row.2.2) && sent && complete

theorem agrees_sound (rows : List (Bool × Held × Answer)) (sent complete : Bool) (h : agrees rows sent complete = true) :
    (∀ row ∈ rows, answer row.1 row.2.1 = row.2.2) ∧ sent = true ∧ complete = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact ⟨h.1.1.2, h.1.2, h.2⟩

end Sigfactory.ForwardedTimeMethods
