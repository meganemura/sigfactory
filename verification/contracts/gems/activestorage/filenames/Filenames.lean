/- The name of a stored file, for every application.

   `sanitized` runs three methods of Ruby's String on the text that the
   name holds, each of which gives a String, and raises where the name
   holds nil. `to_s` of a String is that String. So each text of a name
   is a String or the call raises (`text_is_a_string`). -/
namespace Sigfactory.Filenames

/-- What a call ends with: a name, a text, anything else, or an error. -/
inductive End where
  | name | text | other | raised
  deriving DecidableEq

/-- `sanitized`, for any three functions on texts in place of `encode`,
    `strip`, and `tr`. -/
def sanitized (encode strip replace : String → String) (held : Option String) : Option String :=
  held.map fun text => replace (strip (encode text))

def ending (result : Option String) : End := if result.isSome then .text else .raised

theorem text_is_a_string (encode strip replace : String → String) (held : Option String) :
    ending (sanitized encode strip replace held) = .text ∨ ending (sanitized encode strip replace held) = .raised := by
  cases held <;> simp [ending, sanitized]

/-- What each call of the conformance ends with. -/
def expected (call : String) : End :=
  if call = "filename" then .name else if call = "to_s_of_no_name" then .raised else .text

def agrees (rows : List (String × End)) : Bool :=
  !rows.isEmpty && rows.all fun row => row.2 = expected row.1

theorem agrees_sound (rows : List (String × End)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = expected row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.Filenames
