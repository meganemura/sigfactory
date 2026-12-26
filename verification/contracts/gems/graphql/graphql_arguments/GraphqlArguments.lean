/- What an argument of a GraphQL resolver gets, for every application.

   graphql-ruby validates a query first and then casts each value. A cast
   answers nil for a value it does not read, so a nil reaches a method in
   two ways: the query says null where the argument may be null, or the
   validation let a value through that the cast does not read. The model
   says that the first is the only one while the validation runs, and that
   the class holds in both. -/
namespace Sigfactory.GraphqlArguments

inductive Kind where
  | integer | float | string | id | boolean | date | time | enum
  deriving DecidableEq

inductive Class where
  | nothing | integer | float | string | truth | date | time
  deriving DecidableEq

/-- What a query sends: null, a value that the cast of the type reads, or
    one that it does not. An enum's values are an Integer or a String here. -/
inductive Input where
  | null
  | read (whole : Bool)
  | unread
  deriving DecidableEq

/-- The class of a value that the cast reads. `whole` picks a value of the
    enum. -/
def reads (whole : Bool) : Kind → Class
  | .integer => .integer
  | .float => .float
  | .string | .id => .string
  | .boolean => .truth
  | .date => .date
  | .time => .time
  | .enum => if whole then .integer else .string

/-- The cast of a type: nil for null and for a value it does not read. -/
def cast (kind : Kind) : Input → Class
  | .null | .unread => .nothing
  | .read whole => reads whole kind

/-- The validation refuses a value that the cast reads as nil, and null
    where the argument is required. -/
def valid (required : Bool) : Input → Bool
  | .null => !required
  | .read _ => true
  | .unread => false

/-- What the method gets: `none` where it does not run. A required argument
    whose value is null raises in the cast, validated or not. -/
def got (validated required : Bool) (kind : Kind) (input : Input) : Option Class :=
  if validated && !valid required input then none
  else if required && input = .null then none
  else some (cast kind input)

def fits (kind : Kind) (required : Bool) (c : Class) : Bool :=
  (c = .nothing && !required) || c = reads true kind || c = reads false kind

/-- While the validation runs, a method gets the class of its argument, and
    nil only where the argument may be null. -/
theorem got_fits (required : Bool) (kind : Kind) (input : Input) :
    ∀ c, got true required kind input = some c → fits kind required c = true := by
  intro c h
  cases input with
  | read whole => cases whole <;> cases required <;> cases kind <;> simp_all [got, valid, cast, reads, fits] <;> subst h <;> decide
  | null => cases required <;> cases kind <;> simp_all [got, valid, cast, fits]
  | unread => cases required <;> cases kind <;> simp_all [got, valid]

/-- With no validation, the class still holds once nil is allowed. -/
theorem unvalidated_fits (required : Bool) (kind : Kind) (input : Input) :
    ∀ c, got false required kind input = some c → fits kind false c = true := by
  intro c h
  cases input with
  | read whole => cases whole <;> cases required <;> cases kind <;> simp_all [got, valid, cast, reads, fits] <;> subst h <;> decide
  | null => cases required <;> cases kind <;> simp_all [got, valid, cast, fits]
  | unread => cases required <;> cases kind <;> simp_all [got, valid, cast, fits]

/-- With no validation, a required argument can be nil: a value that the
    cast does not read. So the gem types no required argument then. -/
theorem no_validation_lets_nil_in :
    got false true .integer .unread = some .nothing ∧ fits .integer true .nothing = false := by decide

/-- The checker of one run: a type, whether it was required, and the
    classes that the methods got. Each class is seen, and no other. -/
def agrees (rows : List (Kind × Bool × List Class)) : Bool :=
  !rows.isEmpty && rows.all fun (kind, required, seen) =>
    seen.all (fits kind required) && seen.contains (reads true kind) && seen.contains (reads false kind) && (required || seen.contains .nothing)

theorem agrees_sound (rows : List (Kind × Bool × List Class)) (h : agrees rows = true) :
    ∀ row ∈ rows, ∀ c ∈ row.2.2, fits row.1 row.2.1 c = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  intro row hrow c hc
  exact (h.2 row hrow).1.1.1 c hc

end Sigfactory.GraphqlArguments
