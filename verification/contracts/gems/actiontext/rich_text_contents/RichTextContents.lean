/- What a serialized column reads whose coder is Action Text's content.

   A read hands the stored text to the coder's `load`, which makes a content
   of any value that is not nil or false. A write is cast the same way: the
   coder's `dump` gives a text, or nil for nil, and that text is loaded. So a
   read gives a content or nil, whatever was written. A step that raises
   gives no value, and the model has none for it. -/
namespace Sigfactory.RichTextContents

/-- What a read gives. -/
inductive Value where
  | content (text : String)
  | none
  deriving DecidableEq

/-- `new(content) if content`, on what the database holds. -/
def load : Option String → Value
  | some text => .content text
  | Option.none => .none

/-- `Serialized#deserialize`: the value itself where it is what the coder loads for nil, which is nil. -/
def read (stored : Option String) : Value := if stored = Option.none then .none else load stored

/-- `Mutable#cast`: `deserialize(serialize(value))`, for a value and what `dump` makes of it. -/
def cast {Written : Type} (dump : Written → String) (written : Option Written) : Value := read (written.map dump)

theorem read_gives_a_content_or_nil (stored : Option String) : (∃ text, read stored = .content text) ∨ (stored = Option.none ∧ read stored = .none) := by
  cases stored <;> simp [read, load]

theorem cast_gives_nil_for_nil_alone {Written : Type} (dump : Written → String) (written : Option Written) : cast dump written = .none ↔ written = Option.none := by
  cases written <;> simp [cast, read, load]

/-- One write: whether it was a value, and the class of the read before the save and after. -/
def row (seen : Bool × String × String) : Bool :=
  let expected := if seen.1 then "ActionText::Content" else "NilClass"
  seen.2.1 == expected && seen.2.2 == expected

/-- What the conformance saw. -/
def agrees (rows : List (Bool × String × String)) : Bool := rows.any (·.1) && rows.any (fun seen => !seen.1) && rows.all row

end Sigfactory.RichTextContents
