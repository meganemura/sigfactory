/- What a moved time is, for every application.

   A value is a time in the zone, a plain Time, a DateTime, or a Date. A step
   changes a part of it, adds to it, or takes the start or the end of its day.
   Each step but the last two keeps the class of any value, and those two keep
   the class of what acts like a time (`step_keeps`). The bodies of the
   calendar ask a Date for neither (`body_keeps`), so any list of their steps
   gives the class of the receiver, and a zoned time is wrapped again after
   what its Time gives (`sent_in_zone`). A Date moved by hours is no Date
   (`hours_leave_date`), so the moves that take a count have a type for an
   Integer alone. Ruby decodes the classes that one run saw. -/
namespace Sigfactory.MovedTimes

inductive Kind where
  | zoned
  | time
  | dateTime
  | date
  deriving DecidableEq, Repr

def acts : Kind → Bool
  | .date => false
  | _ => true

/-- One step of a body. -/
inductive Step where
  | change
  | advance (days : Int)
  | startOfDay
  | endOfDay
  /-- `first_hour`, `last_hour`, and `midnight` behind a test of `acts_like?`. -/
  | hourOf
  /-- What a Duration of hours adds. -/
  | hours (count : Int)
  deriving DecidableEq, Repr

def step : Kind → Step → Kind
  | .date, .startOfDay => .zoned
  | .date, .endOfDay => .zoned
  | .date, .hours _ => .zoned
  | kind, _ => kind

theorem step_keeps (kind : Kind) (each : Step) (h : acts kind = true) : step kind each = kind := by
  cases kind <;> cases each <;> simp_all [acts, step]

/-- The steps that a body of the calendar takes with a whole count. -/
def calendar : Step → Bool
  | .change => true
  | .advance _ => true
  | .hourOf => true
  | _ => false

def moved (steps : List Step) (from_ : Kind) : Kind := steps.foldl step from_

theorem body_keeps (steps : List Step) (kind : Kind) (h : steps.all calendar = true) : moved steps kind = kind := by
  unfold moved
  induction steps with
  | nil => rfl
  | cons each rest ih =>
    simp only [List.all_cons, Bool.and_eq_true] at h
    have same : step kind each = kind := by
      cases kind <;> cases each <;> simp_all [calendar, step]
    simpa [same] using ih h.2

theorem timed_keeps (steps : List Step) (kind : Kind) (h : acts kind = true) : moved steps kind = kind := by
  unfold moved
  induction steps with
  | nil => rfl
  | cons each rest ih => simpa [step_keeps kind each h] using ih

theorem hours_leave_date (count : Int) : moved [.hours count] .date ≠ .date := by simp [moved, step]

/-- `wrap_with_time_zone`: what acts like a time is a time in the zone again. -/
def wrap (kind : Kind) : Kind := if acts kind then .zoned else kind

/-- A zoned time holds a Time, or the DateTime that it was made with, and
    whatever steps that one takes come back in the zone. -/
theorem sent_in_zone (steps : List Step) (held : Kind) (h : held = .time ∨ held = .dateTime) : wrap (moved steps held) = .zoned := by
  have timed : acts held = true := by rcases h with h | h <;> simp [h, acts]
  rw [timed_keeps steps held timed]
  rcases h with h | h <;> simp [h, wrap, acts]

/-- What a body gives of the values that it moved. -/
inductive Shape where
  | value
  | put
  | range
  | days
  | question
  | whole
  | float
  deriving DecidableEq, Repr

def shape (name : String) : Shape :=
  if name == "in_time_zone" then .put
  else if name == "all_day" then .days
  else if ["all_week", "all_month", "all_quarter", "all_year"].contains name then .range
  else if ["on_weekend?", "on_weekday?"].contains name then .question
  else if ["quarter", "seconds_until_end_of_day"].contains name then .whole
  else if name == "seconds_since_midnight" then .float
  else .value

/-- The classes that a method gives on a receiver of the class named. -/
def given (receiver name : String) : List String :=
  match shape name with
  | .value => [receiver]
  | .put => ["ActiveSupport::TimeWithZone"]
  | .range => ["Range of " ++ receiver]
  | .days => ["Range of " ++ if receiver == "Date" then "ActiveSupport::TimeWithZone" else receiver]
  | .question => ["FalseClass", "TrueClass"]
  | .whole => ["Integer"]
  | .float => ["Float"]

/-- What the conformance saw: a receiver, the methods that gave the same
    classes there, and these classes. -/
def agrees (seen : List (String × List String × List String)) : Bool :=
  !seen.isEmpty && seen.all (fun row => !row.2.2.isEmpty && row.2.1.all (fun name => row.2.2.all (given row.1 name).contains))

theorem agrees_sound (seen : List (String × List String × List String)) (h : agrees seen = true) :
    ∀ row ∈ seen, ∀ name ∈ row.2.1, ∀ gave ∈ row.2.2, gave ∈ given row.1 name := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem] at h
  exact fun row held name within gave inside => (h.2 row held).2 name within gave inside

end Sigfactory.MovedTimes
