/- What the two methods that has_rich_text makes give, for every record.

   The reader is `rich_text_name || build_rich_text_name`: the record that
   the has_one holds, or else the one that the build makes. The predicate is
   `present?` of what the has_one holds, which ends with `!` and so gives a
   bool for every answer of `blank?`, on a rich text and on nil. -/
namespace Sigfactory.RichTextReaders

/-- `rich_text_name || build_rich_text_name`; a has_one gives a record or nil. -/
def reader {Text : Type} (held : Option Text) (built : Text) : Text := held.getD built

/-- What `blank?` gives: any value, of which Ruby takes some as true. -/
inductive Answer where
  | truthy
  | falsy

/-- `!blank?` -/
def present : Answer → Bool
  | .truthy => false
  | .falsy => true

/-- The reader gives the text that the has_one holds, and the built one only where it holds none. -/
theorem reader_gives_a_text {Text : Type} (held : Option Text) (built : Text) : held = some (reader held built) ∨ (held = none ∧ reader held built = built) := by
  cases held <;> simp [reader]

/-- One record: the classes of what the predicate and the reader gave. -/
def row (seen : String × String) : Bool := (seen.1 == "TrueClass" || seen.1 == "FalseClass") && seen.2 == "ActionText::RichText"

/-- What the conformance saw. -/
def agrees (rows : List (String × String)) : Bool := !rows.isEmpty && rows.all row

end Sigfactory.RichTextReaders
