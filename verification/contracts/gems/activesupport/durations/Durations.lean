/- What a length of time gives, for every application.

   A Duration holds a number and its parts. Each unit, and each operator but
   `/`, ends in a new Duration, or raises, whatever the number and the other
   operand are (`operator_gives`). `ago` and `since` start from a time of the
   zone and move it part by part, and each step gives a time of the zone for
   one, so any list of parts gives one (`moved_in_zone`). `/` gives a number
   for another Duration (`divided_is_open`), so the contract leaves it out.
   Ruby decodes the classes that one run saw. -/
namespace Sigfactory.Durations

/-- A value as the bodies tell it apart. -/
inductive Value where
  | number
  | duration
  | other
  deriving DecidableEq, Repr

inductive Sign where
  | plus
  | minus
  | times
  | modulo
  | divide
  deriving DecidableEq, Repr

/-- What an operator of a Duration gives, `none` where it raises. -/
def operate : Sign → Value → Option Value
  | .plus, _ => some .duration
  | .minus, _ => some .duration
  | .times, .other => none
  | .times, _ => some .duration
  | .modulo, .other => none
  | .modulo, _ => some .duration
  | .divide, .other => none
  | .divide, .duration => some .number
  | .divide, .number => some .duration

theorem operator_gives (sign : Sign) (typed : sign ≠ .divide) (operand given : Value)
    (h : operate sign operand = some given) : given = .duration := by
  cases sign <;> cases operand <;> simp_all [operate]

theorem divided_is_open : operate .divide .duration ≠ operate .divide .number := by decide

/-- A time: in the zone, or a plain one. -/
inductive Time where
  | zoned
  | plain
  deriving DecidableEq, Repr

/-- One part of a length: a number of seconds, which `since` adds, or a count
    of days and longer, which `advance` moves on the calendar. -/
inductive Part where
  | clock (count : Int)
  | calendar (count : Int)
  deriving DecidableEq, Repr

/-- Each step gives the kind of time that it is given. -/
def step : Time → Part → Time
  | time, _ => time

def moved (parts : List Part) (from_ : Time) : Time := parts.foldl step from_

theorem moved_in_zone (parts : List Part) : moved parts .zoned = .zoned := by
  unfold moved
  induction parts with
  | nil => rfl
  | cons part rest ih => simpa [step] using ih

/-- `Time.current` with a zone, and with none. -/
def current (zone : Bool) : Time := if zone then .zoned else .plain

theorem no_zone_is_plain (parts : List Part) : moved parts (current false) = .plain := by
  unfold moved
  induction parts with
  | nil => rfl
  | cons part rest ih => simpa [step] using ih

/-- The class that a method gives, by its name. -/
def given (name : String) : Option String :=
  if ["second", "seconds", "minute", "minutes", "hour", "hours", "day", "days", "week", "weeks", "fortnight", "fortnights"].map ("Numeric#" ++ ·) |>.contains name then some "ActiveSupport::Duration"
  else if ["month", "months", "year", "years"].map ("Integer#" ++ ·) |>.contains name then some "ActiveSupport::Duration"
  else if ["+", "-", "*", "%", "-@"].map ("ActiveSupport::Duration#" ++ ·) |>.contains name then some "ActiveSupport::Duration"
  else if ["ago", "until", "before", "since", "from_now", "after"].map ("ActiveSupport::Duration#" ++ ·) |>.contains name then some "ActiveSupport::TimeWithZone"
  else if name == "ActiveSupport::Duration#to_i" then some "Integer"
  else none

/-- What the conformance saw: each method with the classes it gave, that a
    Duration sent each name that the gem declares to its number, and that it
    defines every other one. -/
def agrees (seen : List (String × List String)) (sent complete : Bool) : Bool :=
  !seen.isEmpty && seen.all (fun row => !row.2.isEmpty && row.2.all (fun name => given row.1 == some name)) && sent && complete

theorem agrees_sound (seen : List (String × List String)) (sent complete : Bool) (h : agrees seen sent complete = true) :
    (∀ row ∈ seen, ∀ name ∈ row.2, given row.1 = some name) ∧ sent = true ∧ complete = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact ⟨fun row held name within => (h.1.1.2 row held).2 name within, h.1.2, h.2⟩

end Sigfactory.Durations
