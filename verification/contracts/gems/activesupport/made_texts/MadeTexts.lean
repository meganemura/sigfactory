/- What the methods that make a text give, for every application.

   Each body is a line of steps from the receiver to its last value. A copy
   and the text of a String are a String, a change in place gives back the
   value that was changed, and a new text is a String. So whatever the
   patterns, the rules, and the words are, the last value is a String
   (`made_is_text`), but where a step gives a value from outside, as an
   omission does. compact_blank keeps some elements of the list and adds
   none (`compact_within`). Ruby decodes what one run saw. -/
namespace Sigfactory.MadeTexts

inductive Kind where
  | text
  | other
  deriving DecidableEq, Repr

/-- One step of a body. `changed` holds how the step wrote in the value, of
    which its class does not know. -/
inductive Step where
  | copy
  | changed (how : Nat)
  | slice (start length : Nat)
  | fresh
  | outside (kind : Kind)
  deriving DecidableEq, Repr

def Step.run : Kind → Step → Kind
  | kind, .copy => kind
  | kind, .changed _ => kind
  | kind, .slice _ _ => kind
  | _, .fresh => .text
  | _, .outside kind => kind

def run (steps : List Step) (receiver : Kind) : Kind := steps.foldl Step.run receiver

/-- A step that hands on no value from outside. -/
def Step.own : Step → Bool
  | .outside _ => false
  | _ => true

/-- A body of own steps gives a text for a text, with any number of
    patterns and rules. -/
theorem made_is_text (steps : List Step) (own : steps.all Step.own = true) : run steps .text = .text := by
  refine List.foldlRecOn (motive := (· = Kind.text)) steps Step.run rfl ?_
  intro _ rfl step member
  have allowed := List.all_eq_true.mp own step member
  cases step <;> simp_all [Step.run, Step.own]

/-- `remove` with these patterns: a copy, changed once for each. -/
def remove (patterns : List Nat) : List Step := .copy :: patterns.map .changed

theorem remove_is_text (patterns : List Nat) : run (remove patterns) .text = .text :=
  made_is_text _ (by simp [remove, Step.own, List.all_map, Function.comp_def])

/-- The changes made by remove! may return anything. The body discards
    each result and ends with the original receiver's identity. -/
def removeBang {α β : Type} (receiver : α) (results : List β) : α :=
  results.foldl (fun original _ => original) receiver

theorem removeBang_identity {α β : Type} (receiver : α) (results : List β) :
    removeBang receiver results = receiver := by
  induction results with
  | nil => rfl
  | cons _ _ ih => exact ih

/-- Humanize starts with a copy of the converted word. The rules and
    optional transformations change that copy and discard their results. -/
theorem humanize_is_text (changes : List Nat) :
    run (.copy :: changes.map .changed) .text = .text :=
  made_is_text _ (by simp [Step.own, List.all_map, Function.comp_def])

/-- A singular count copies the word. Inflection changes only the copy. -/
def pluralize (one : Bool) (changes : List Nat) : List Step :=
  if one then [.copy] else .copy :: changes.map .changed

theorem pluralize_is_text (one : Bool) (changes : List Nat) :
    run (pluralize one changes) .text = .text := by
  cases one
  · exact made_is_text _ (by simp [pluralize, Step.own, List.all_map, Function.comp_def])
  · rfl

/-- `truncate` with an omission: a cut shorter than it gives a copy of it. -/
def truncate (short : Bool) (omission : Kind) : List Step :=
  if short then [.outside omission, .copy] else [.slice 0 1, .changed 0]

/-- With no options the omission is a text, and so is every result. -/
theorem truncate_is_text (short : Bool) : run (truncate short .text) .text = .text := by cases short <;> rfl

/-- With options it may be anything, which is why that call has no type. -/
theorem truncate_omission : run (truncate true .other) .text = .other := rfl

/-- `reject(&:blank?)` over a list. -/
def compact {α : Type} (blank : α → Bool) (list : List α) : List α := list.filter (!blank ·)

/-- So a list of the elements' type holds the result. -/
theorem compact_within {α : Type} (blank : α → Bool) (list : List α) (holds : α → Prop) (all : ∀ x ∈ list, holds x) :
    ∀ x ∈ compact blank list, holds x := fun x held => all x (List.mem_filter.mp held).1

/-- The class that a method gives, by its name. -/
def given (name : String) : Option String :=
  if ["String#remove", "String#remove!", "String#squish", "String#demodulize", "String#humanize", "String#underscore", "String#pluralize", "String#singularize", "String#truncate", "String#parameterize", "Array#to_sentence",
      "ActiveSupport::MessageVerifier#generate", "ActiveSupport::Digest::<<self#hexdigest", "ActiveSupport::JSON::<<self#encode"].contains name then some "String"
  else if name == "Array#compact_blank" then some "Array"
  else if name == "Hash#compact_blank" then some "Hash"
  else none

/-- What the conformance saw: each method with the classes it gave. -/
def agrees (seen : List (String × List String)) : Bool :=
  !seen.isEmpty && seen.all (fun row => !row.2.isEmpty && row.2.all (fun name => given row.1 == some name))

theorem agrees_sound (seen : List (String × List String)) (h : agrees seen = true) :
    ∀ row ∈ seen, ∀ name ∈ row.2, given row.1 = some name := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact fun row held name within => (h.2 row held).2 name within

/-- What compact_blank kept, by whether the element is blank. -/
def keeps (seen : List (Bool × Bool)) : Bool :=
  !seen.isEmpty && seen.all (fun row => row.2 == !row.1)

end Sigfactory.MadeTexts
