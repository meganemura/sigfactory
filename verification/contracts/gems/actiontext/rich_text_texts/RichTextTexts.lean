/- The text of a rich text record, `body&.to_plain_text.to_s`.

   The body is a content or nil. A content's text is a String, or the call
   raises and there is no value; nil skips the call and stays nil. `to_s`
   of a String is that String, and `to_s` of nil is the empty one. So where
   the body of the method gives a value, it is a String. -/
namespace Sigfactory.RichTextTexts

inductive Value where
  | text (letters : String)
  | nil
  deriving DecidableEq

/-- `body&.to_plain_text`, where `plain` is the text a content gives, or no value. -/
def asked {Content : Type} (plain : Content → Option String) : Option Content → Option Value
  | some content => (plain content).map .text
  | none => some .nil

/-- `to_s`, of Ruby's own String and NilClass. -/
def toS : Value → Value
  | .text letters => .text letters
  | .nil => .text ""

def text {Content : Type} (plain : Content → Option String) (body : Option Content) : Option Value := (asked plain body).map toS

theorem text_is_a_string {Content : Type} (plain : Content → Option String) (body : Option Content) (value : Value)
    (gives : text plain body = some value) : ∃ letters, value = .text letters := by
  cases body with
  | none => exact ⟨"", by simpa [text, asked, toS, eq_comm] using gives⟩
  | some content =>
    cases found : plain content with
    | none => simp [text, asked, found] at gives
    | some letters => exact ⟨letters, by simpa [text, asked, toS, found, eq_comm] using gives⟩

/-- What the conformance saw: the class of the body and of the text. -/
def agrees (rows : List (String × String)) : Bool :=
  rows.any (·.1 == "NilClass") && rows.any (·.1 == "ActionText::Content") && rows.all (·.2 == "String")

end Sigfactory.RichTextTexts
