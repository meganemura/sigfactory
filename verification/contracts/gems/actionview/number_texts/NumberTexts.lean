/- What number_to_currency and number_with_delimiter give, for every value,
   every format, and every way to write the number.

   The helper gives nil for nil and for false. For any other value it asks
   whether Ruby reads a Float from it, raises where the call asks for that
   and Ruby reads none, and otherwise writes the text. It marks the text as
   safe where the value is a number or says that it is safe itself. So the
   call gives nil only for an absent value (`nil_only_for_none`), and an
   unsafe text only for words (`a_number_is_safe`). Ruby decodes what one
   run saw. -/
namespace Sigfactory.NumberTexts

inductive Kind where
  | absent
  | number
  | words
  deriving DecidableEq

/-- What a call gives: a text with its words and whether it is marked as
    safe, nil, or the error. -/
inductive Result where
  | nothing
  | text (words : String) (safe : Bool)
  | raised
  deriving DecidableEq

/-- The body of the helper. `write` is what the converter writes for the
    value, whatever the options and the locale are. -/
def helper (kind : Kind) (safe strict : Bool) (write : String) : Result :=
  match kind with
  | .absent => .nothing
  | .number => .text write true
  | .words => if strict then .raised else .text write safe

theorem nil_only_for_none (kind : Kind) (safe strict : Bool) (write : String) :
    helper kind safe strict write = .nothing ↔ kind = .absent := by
  cases kind <;> cases strict <;> simp [helper]

theorem a_number_is_safe (safe strict : Bool) (write : String) : helper .number safe strict write = .text write true := rfl

/-- Words that no one marked as safe stay unsafe, so the view escapes them. -/
theorem words_stay_unmarked (write : String) : helper .words false false write = .text write false := rfl

/-- The class of a result, as the conformance reads it. -/
inductive Given where
  | nothing
  | safe
  | unmarked
  | raised
  | other
  deriving DecidableEq

def Result.given : Result → Given
  | .nothing => .nothing
  | .text _ true => .safe
  | .text _ false => .unmarked
  | .raised => .raised

/-- What is written does not decide the class of the result. -/
theorem the_format_is_free (kind : Kind) (safe strict : Bool) (one other : String) :
    (helper kind safe strict one).given = (helper kind safe strict other).given := by
  cases kind <;> cases strict <;> cases safe <;> rfl

/-- What the conformance saw: the kind of each value, whether it says it is
    safe, whether the call asks to raise, and what the call gave. -/
def agrees (seen : List (Kind × Bool × Bool × Given)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2.2.2 = (helper row.1 row.2.1 row.2.2.1 "").given))

theorem agrees_sound (seen : List (Kind × Bool × Bool × Given)) (h : agrees seen = true) :
    ∀ row ∈ seen, ∀ write, row.2.2.2 = (helper row.1 row.2.1 row.2.2.1 write).given := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row held write
  rw [h.2 row held]
  exact the_format_is_free _ _ _ _ _

end Sigfactory.NumberTexts
