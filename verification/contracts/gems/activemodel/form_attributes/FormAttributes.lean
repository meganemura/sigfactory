/- What a reader of ActiveModel::Attributes gives, for every application.

   A write stores the value as it is, and the first read casts it with the
   attribute's type. Active Model's Dirty then replaces the attribute with
   what the type reads back from its own serialized value (`applied`).
   No other body of Active Model writes the value an object holds.

   A cast calls a conversion of the value for a value that is not of
   Ruby's own classes, and keeps what it gives. So the class holds where
   the conversion gives what Ruby's own gives (`honest`), and
   `a_conversion_can_break_it` shows why the contract says so. -/
namespace Sigfactory.FormAttributes

/-- What a type casts to. A decimal with a scale of 0 or less is rounded
    to an Integer. -/
inductive Kind where
  | integer | float | decimal | wholeDecimal | boolean | string
  deriving DecidableEq

inductive Class where
  | nothing | integer | float | bigDecimal | truth | string | another
  deriving DecidableEq

/-- What is written: nothing, a blank String, a value Ruby's own classes
    settle, or an object whose conversion gives a value of a class, or
    raises (`none`). -/
inductive Input where
  | absent
  | blank
  | plain
  | object (conversion : Option Class)
  deriving DecidableEq

/-- The class a conversion of Ruby's own gives for the type. -/
def converted : Kind → Class
  | .integer => .integer
  | .float => .float
  | .decimal | .wholeDecimal => .bigDecimal
  | .boolean => .truth
  | .string => .string

/-- What the reader gives where it is not nil. -/
def reads : Kind → Class
  | .wholeDecimal => .integer
  | kind => converted kind

/-- The scale of a decimal: `round` of a BigDecimal, with a scale of 0. -/
def rounded : Kind → Class → Class
  | .wholeDecimal, .bigDecimal => .integer
  | _, got => got

/-- The cast: `none` where it raises, so that no value is read. An
    Integer's cast rescues, and gives nil. A Boolean asks a set. -/
def cast : Kind → Input → Option Class
  | _, .absent => some .nothing
  | .string, .blank => some .string
  | _, .blank => some .nothing
  | kind, .plain => some (reads kind)
  | .boolean, .object _ => some .truth
  | .integer, .object none => some .nothing
  | _, .object none => none
  | kind, .object (some got) => some (rounded kind got)

def fits (kind : Kind) (got : Class) : Bool := got = .nothing || got = reads kind

/-- A value whose conversion gives what Ruby's own classes give. -/
def honest (kind : Kind) : Input → Bool
  | .object (some got) => got = converted kind
  | _ => true

theorem cast_fits (kind : Kind) (input : Input) (h : honest kind input = true) :
    ∀ got, cast kind input = some got → fits kind got = true := by
  intro got hcast
  cases input with
  | object conversion =>
    cases conversion with
    | none => cases kind <;> simp_all [cast, fits, reads, converted]
    | some c => cases kind <;> cases c <;> simp_all [cast, fits, reads, converted, rounded, honest]
  | _ => cases kind <;> simp_all [cast, fits, reads, converted]

/-- What an object goes through: a write, or Dirty applying its changes. -/
inductive Step where
  | write (input : Input)
  | applied
  deriving DecidableEq

/-- A value that was read is cast again from its own class. -/
def again : Class → Input
  | .nothing => .absent
  | _ => .plain

def step (kind : Kind) (held : Class) : Step → Option Class
  | .write input => cast kind input
  | .applied => cast kind (again held)

/-- What the reader gives after the steps, `none` where one raised. -/
def run (kind : Kind) : Class → List Step → Option Class
  | held, [] => some held
  | held, one :: rest => (step kind held one).bind fun next => run kind next rest

def keeps (kind : Kind) : Step → Bool
  | .write input => honest kind input
  | .applied => true

/-- Every read gives nil or the class of the type, whatever was written
    before it and however often the changes were applied. -/
theorem every_read_fits (kind : Kind) (steps : List Step) :
    ∀ held, fits kind held = true → steps.all (keeps kind) = true →
      ∀ got, run kind held steps = some got → fits kind got = true := by
  induction steps with
  | nil => intro held hheld _ got hrun; simp [run] at hrun; exact hrun ▸ hheld
  | cons one rest ih =>
    intro held hheld hall got hrun
    simp only [List.all_cons, Bool.and_eq_true] at hall
    simp only [run, Option.bind_eq_some_iff] at hrun
    obtain ⟨next, hstep, hrest⟩ := hrun
    refine ih next ?_ hall.2 got hrest
    cases one with
    | write input => exact cast_fits kind input hall.1 next hstep
    | applied =>
      refine cast_fits kind (again held) ?_ next hstep
      cases held <;> rfl

/-- An object whose `to_i` gives a String is read as that String. -/
theorem a_conversion_can_break_it :
    cast .integer (.object (some .string)) = some .string ∧ fits .integer .string = false := by decide

/-- A write of one name leaves every other name as it was. -/
def written {N V : Type} [DecidableEq N] (set : N → V) (name : N) (value : V) : N → V :=
  fun other => if other = name then value else set other

theorem a_write_is_of_one_name {N V : Type} [DecidableEq N] (set : N → V) (name other : N) (value : V)
    (h : other ≠ name) : written set name value other = set other := by simp [written, h]

/-- What the conformance saw: each type's reader gave a value that is not
    nil, and only classes that fit. -/
def agrees (rows : List (Kind × List Class)) : Bool :=
  !rows.isEmpty && rows.all fun (kind, seen) => seen.contains (reads kind) && seen.all (fits kind)

theorem agrees_sound (rows : List (Kind × List Class)) (h : agrees rows = true) :
    ∀ row ∈ rows, ∀ got ∈ row.2, fits row.1 got = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  intro row hrow got hgiven
  exact (h.2 row hrow).2 got hgiven

end Sigfactory.FormAttributes
