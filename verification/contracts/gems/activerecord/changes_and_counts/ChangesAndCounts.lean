/- What a record says it changed, and a count asked in SQL, for every
   application.

   `changes` asks the tracker of what the record changed since it was
   read, and `previous_changes` and `saved_changes` the tracker of the
   last save, which is Active Model's empty one where there was none. A
   tracker of attributes builds a hash with indifferent access, a class
   below Ruby's Hash, and the empty one gives a plain hash. So each value
   is a Hash (`changes_are_a_hash`). `count_by_sql` ends in `to_i`, which
   gives an Integer or raises (`count_is_an_integer`). -/
namespace Sigfactory.ChangesAndCounts

/-- The class of a value: a hash with indifferent access, a plain hash, an
    Integer, or anything else. -/
inductive Class where
  | tracked | plain | integer | other
  deriving DecidableEq

/-- What a tracker variable of a record holds. -/
inductive Tracker where
  | attributes | forced | none

def changes : Tracker → Class
  | .attributes => .tracked
  | .forced => .tracked
  | .none => .plain

def isHash (value : Class) : Bool := value = .tracked || value = .plain

/-- The variable of the last save, as `mutations_before_last_save` reads
    it: nil becomes the empty tracker. -/
def lastSave (held : Option Tracker) : Tracker := held.getD .none

theorem changes_are_a_hash (tracker : Tracker) : isHash (changes tracker) = true := by
  cases tracker <;> rfl

theorem last_changes_are_a_hash (held : Option Tracker) : isHash (changes (lastSave held)) = true :=
  changes_are_a_hash _

/-- `to_i` of a value of the database: an Integer, or it raises. -/
def count (toInteger : Option Int) : Option Class := toInteger.map fun _ => .integer

theorem count_is_an_integer (toInteger : Option Int) (result : Class) (h : count toInteger = some result) : result = .integer := by
  cases toInteger <;> simp_all [count]

def counts : List String := ["count_by_sql", "count_by_sql_of_a_text", "count_by_sql_of_no_row"]

/-- A count is an Integer, and every other call gives a Hash. -/
def fits (call : String) (result : Class) : Bool :=
  if counts.contains call then result = .integer else isHash result

def agrees (rows : List (String × Class)) : Bool :=
  !rows.isEmpty && rows.all fun row => fits row.1 row.2

theorem agrees_sound (rows : List (String × Class)) (h : agrees rows = true) : ∀ row ∈ rows, fits row.1 row.2 = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  exact h.2

end Sigfactory.ChangesAndCounts
