/- The classes of the atoms of a Parslet grammar, for every application.

   The model holds, for each word of a grammar, the class of the atom it
   gives. Most words are defined once, and make an object of one class
   whatever they are called on (`words_ignore_the_atom`). A sequence and an
   alternative define `>>` and `|` again, to grow in place of nesting, and
   give an object of their own class, which is the class the first
   definition gives too (`growing_keeps_the_class`). So a word gives one
   class on every atom (`one_class`). Ruby decodes what the conformance
   saw. -/
namespace Sigfactory.GrammarAtoms

inductive Kind where
  | str | re | repetition | ignored | sequence | alternative | lookahead | named | capture
deriving DecidableEq

inductive Word where
  | repeat | maybe | ignore | andThen | orElse | absent | present | as | capture
deriving DecidableEq

/-- What the words of `Parslet::Atoms::DSL` make. -/
def made : Word → Kind
  | .repeat | .maybe => .repetition
  | .ignore => .ignored
  | .andThen => .sequence
  | .orElse => .alternative
  | .absent | .present => .lookahead
  | .as => .named
  | .capture => .capture

/-- Which definition an atom answers a word with: its own class's, whose
    body is `self.class.new`, or the shared one. -/
def gives : Kind → Word → Kind
  | .sequence, .andThen => .sequence
  | .alternative, .orElse => .alternative
  | _, word => made word

theorem growing_keeps_the_class :
    gives .sequence .andThen = made .andThen ∧ gives .alternative .orElse = made .orElse := ⟨rfl, rfl⟩

theorem one_class (atom : Kind) (word : Word) : gives atom word = made word := by
  cases atom <;> cases word <;> rfl

theorem words_ignore_the_atom (first second : Kind) (word : Word) : gives first word = gives second word := by
  rw [one_class, one_class]

/-- The checker `certify` asks about one run: the atom, the word, and the
    class of what it gave. -/
def agrees (rows : List (Kind × Word × Kind)) : Bool :=
  rows.all fun (atom, word, seen) => seen == gives atom word

theorem agrees_sound (rows : List (Kind × Word × Kind)) (h : agrees rows = true) :
    ∀ row ∈ rows, row.2.2 = made row.2.1 := by
  intro row held
  have one := List.all_eq_true.mp h row held
  rw [← one_class row.1 row.2.1]
  simpa using one

end Sigfactory.GrammarAtoms
