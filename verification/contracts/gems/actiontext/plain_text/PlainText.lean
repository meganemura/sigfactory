/- The text of a document without its markup, for every document.

   The reducer gives one value for the whole document, whatever the rules
   of its nodes give, and the last step asks that value for `chomp`. A
   String gives a String, and a value of another class has no such method,
   so the call raises. So where the body gives a value it is a String
   (`given_is_text`), and so is the one the fragment keeps
   (`kept_is_text`). Ruby decodes the classes that one run saw. -/
namespace Sigfactory.PlainText

inductive Value where
  | text (length : Nat)
  | other
  deriving DecidableEq, Repr

/-- A document: a node with its children, and the rule of its kind. -/
inductive Node where
  | node (rule : List Value → Value) (children : List Node)

/-- `BottomUpReducer#reduce`: the rule of each node over its children. -/
def reduce : Node → Value
  | .node rule children => rule (children.map reduce)

/-- `text.chomp("")`, with no value where the call raises. -/
def chomp : Value → Option Value
  | .text length => some (.text length)
  | .other => none

def plain (document : Node) : Option Value := chomp (reduce document)

theorem given_is_text (document : Node) (value : Value) (given : plain document = some value) : ∃ length, value = .text length := by
  unfold plain at given
  cases reduced : reduce document with
  | text length => exact ⟨length, by simp_all [chomp]⟩
  | other => simp_all [chomp]

/-- `@plain_text ||= ...`: what the fragment holds after a read that gives. -/
def read (held : Option Value) (document : Node) : Option Value := held.or (plain document)

theorem kept_is_text (document : Node) (reads : Nat) (value : Value)
    (kept : (List.range reads).foldl (fun held _ => read held document) none = some value) : ∃ length, value = .text length := by
  have all : ∀ (calls : List Nat) (held : Option Value), (∀ v, held = some v → ∃ length, v = .text length) →
      ∀ v, calls.foldl (fun held _ => read held document) held = some v → ∃ length, v = .text length := by
    intro calls
    induction calls with
    | nil => intro held text; exact text
    | cons _ rest step =>
      intro held text
      refine step _ ?_
      intro v h
      cases held with
      | none => exact given_is_text document v (by simpa [read] using h)
      | some w => exact text v (by simpa [read] using h)
  exact all _ none (by simp) value kept

/-- The classes that the conformance saw. -/
def agrees (seen : List String) : Bool := !seen.isEmpty && seen.all (· == "String")

end Sigfactory.PlainText
