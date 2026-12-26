/- A record of Devise that hands itself to a method of its mailer's class.

   Ruby's own methods that define a method, run code, or load a file take
   a name, a text, a path, or a module first, and raise for any other
   object. An object with a `to_str` stands for a text, so the contract
   asks the booted app that no record has one. Then a computed name that
   picks one of these methods defines nothing, whatever follows the record
   (`a_record_defines_nothing`), and `a_record_that_stands_for_a_text`
   shows that the condition cannot be dropped. -/
namespace Sigfactory.RecordMails

/-- What the first argument of the call is, or stands for. -/
inductive First where
  | name
  | text
  | path
  | module_
  | record
  deriving DecidableEq

/-- What a method of the mailer's class takes first, and what it defines
    when it takes it, on any class. -/
structure Method (Owner : Type) where
  takes : First → Bool
  defines : List Owner

/-- The classes that a call may define a method on: none where it raises. -/
def call {Owner : Type} (method : Method Owner) (first : First) : List Owner :=
  if method.takes first then method.defines else []

/-- The methods refuse a record. -/
def refuses {Owner : Type} (methods : List (Method Owner)) : Prop := ∀ method ∈ methods, method.takes .record = false

/-- Whichever of the methods the computed name picks, the record defines nothing. -/
theorem a_record_defines_nothing {Owner : Type} (methods : List (Method Owner)) (h : refuses methods) :
    ∀ method ∈ methods, call method .record = [] := by
  intro method there
  simp [call, h method there]

/-- A record that stands for a text runs one that takes a text. -/
theorem a_record_that_stands_for_a_text : ∃ method : Method Nat, method.takes .record = false ∧ call method .text ≠ [] :=
  ⟨⟨fun first => decide (first = .text), [0]⟩, by decide, by decide⟩

/-- What the conformance saw: whether Devise gave the class of its setting,
    and of each method whether it refused the object. -/
def agrees (setting : Bool) (refused : List Bool) : Bool := setting && !refused.isEmpty && refused.all id

theorem agrees_sound (setting : Bool) (refused : List Bool) (h : agrees setting refused = true) : setting = true ∧ ∀ seen ∈ refused, seen = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, id] at h
  exact ⟨h.1.1, h.2⟩

end Sigfactory.RecordMails
