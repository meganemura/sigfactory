/- What the methods of a time in the app's zone give, for every application.

   A zoned time holds a time in UTC and one on the zone's clock. It is made
   from one of them, and each reader makes the other by moving the one it
   has (`utc`, `time`). Time.utc and an offset added to a Time give a Time,
   so both readers give a Time after any calls (`holds_times`), and each
   method gives what Ruby's own method gives for a Time (`given`). Ruby
   decodes the classes that one run saw. -/
namespace Sigfactory.ZonedReads

/-- What a variable holds: a Time, or a value that is none. -/
inductive Kind where
  | time
  | other
  deriving DecidableEq, Repr

/-- The two variables, `none` where the object has not made the value. -/
structure Zoned where
  utc : Option Kind
  time : Option Kind
  deriving DecidableEq, Repr

/-- `transfer_time_values_to_utc_constructor`: a Time in UTC as it is, and
    anything else through Time.utc. -/
def transfer (_ : Kind) : Kind := .time

/-- `incorporate_utc_offset`: a value moved by an offset keeps its class. -/
def moved (value : Kind) : Kind := value

/-- `initialize`: from a time in UTC, or from a local one that is a Time. -/
inductive Made : Zoned → Prop where
  | ofUtc (value : Kind) (known : Option Kind) (h : known = none ∨ known = some .time) :
      Made ⟨some (transfer value), known⟩
  | ofLocal : Made ⟨none, some .time⟩

/-- One call of a reader: each keeps what it makes. -/
inductive Reader where
  | utc
  | time
  deriving DecidableEq, Repr

def read (object : Zoned) : Reader → Zoned
  | .utc => { object with utc := object.utc.or (object.time.map moved) }
  | .time => { object with time := object.time.or (object.utc.map moved) }

/-- Every value that the object holds is a Time, and it holds one. -/
def Times (object : Zoned) : Prop :=
  (object.utc = some .time ∧ (object.time = none ∨ object.time = some .time)) ∨
  (object.time = some .time ∧ (object.utc = none ∨ object.utc = some .time))

theorem made_times {object : Zoned} (made : Made object) : Times object := by
  cases made with
  | ofUtc value known h => exact Or.inl ⟨rfl, h⟩
  | ofLocal => exact Or.inr ⟨rfl, Or.inl rfl⟩

theorem read_times {object : Zoned} (times : Times object) (reader : Reader) : Times (read object reader) := by
  obtain ⟨utc, time⟩ := object
  rcases times with ⟨h, k | k⟩ | ⟨h, k | k⟩ <;> cases reader <;> simp_all [Times, read, moved]

/-- After any calls of the readers, `utc` and `time` both give a Time. -/
theorem holds_times {object : Zoned} (made : Made object) (calls : List Reader) :
    (read (calls.foldl read object) .utc).utc = some .time ∧ (read (calls.foldl read object) .time).time = some .time := by
  have times : ∀ (calls : List Reader) (object : Zoned), Times object → Times (calls.foldl read object) := by
    intro calls
    induction calls with
    | nil => intro _ h; exact h
    | cons call rest step => intro object h; exact step _ (read_times h call)
  have held := times calls object (made_times made)
  generalize calls.foldl read object = last at held
  obtain ⟨utc, time⟩ := last
  rcases held with ⟨h, k | k⟩ | ⟨h, k | k⟩ <;> simp_all [read, moved]

/-- The classes that a method may give, by its name: what Ruby's own
    method gives for the Time that the object holds. -/
def given (name : String) : List String :=
  if ["year", "mon", "month", "day", "mday", "wday", "yday", "hour", "min", "sec", "usec", "nsec", "to_i", "tv_sec"].contains name then ["Integer"]
  else if name == "to_f" then ["Float"]
  else if name == "to_date" then ["Date"]
  else if ["strftime", "to_s", "to_fs", "to_formatted_s", "rfc2822", "rfc822", "httpdate", "xmlschema", "iso8601", "rfc3339"].contains name then ["String"]
  else if ["past?", "future?", "today?", "tomorrow?", "yesterday?", "next_day?", "prev_day?", "between?", "before?", "after?"].contains name then ["FalseClass", "TrueClass"]
  else if name == "change" then ["ActiveSupport::TimeWithZone"]
  else if name == "-" then ["ActiveSupport::TimeWithZone", "Float", "Rational"]
  else []

/-- What the argument of `-` is, as far as a checker knows. -/
inductive Known where
  | time
  | length
  | nothing
  deriving DecidableEq, Repr

/-- What an overload takes: no value, a time, a length or a number, or any
    value. An argument with no known class fits each of them. -/
inductive Takes where
  | bottom
  | time
  | length
  | any
  deriving DecidableEq, Repr

/-- What an overload gives: a number, a time in the zone, or no type. -/
inductive Gives where
  | number
  | zoned
  | untyped
  deriving DecidableEq, Repr

def fits : Known → Takes → Bool
  | .nothing, _ => true
  | _, .any => true
  | .time, .time => true
  | .length, .length => true
  | _, _ => false

/-- The overloads of `-`. -/
def minus : List (Takes × Gives) := [(.bottom, .untyped), (.time, .number), (.length, .zoned), (.any, .untyped)]

/-- What the first overload that fits gives. -/
def typed (argument : Known) (overloads : List (Takes × Gives)) : Option Gives :=
  (overloads.find? (fun row => fits argument row.1)).map (·.2)

/-- What the body gives for an argument of each kind. -/
def subtracted : Known → Gives
  | .time => .number
  | .length => .zoned
  | .nothing => .untyped

/-- Only an argument known to be a time gives a number, and only one known to
    be a length gives a time. Without the first overload an argument that
    nothing is known of would give a number too. -/
theorem minus_types : (∀ argument, typed argument minus = some (subtracted argument)) ∧ typed .nothing minus.tail = some .number := by
  constructor
  · intro argument; cases argument <;> decide
  · decide

/-- What the conformance saw: each method with the classes it gave. -/
def agrees (seen : List (String × List String)) : Bool :=
  !seen.isEmpty && seen.all (fun row => !row.2.isEmpty && row.2.all (given row.1).contains)

theorem agrees_sound (seen : List (String × List String)) (h : agrees seen = true) :
    ∀ row ∈ seen, ∀ name ∈ row.2, name ∈ given row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem] at h
  exact fun row held name within => (h.2 row held).2 name within

end Sigfactory.ZonedReads
