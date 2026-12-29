/- What sum, average, minimum, and maximum of a column give, for every
   column type of the model and every relation.

   `calculate` answers for a relation made with none by itself: the
   Integer 0 for a sum, else nil. Any other relation asks the database,
   which gives a value or NULL, and `type_cast_calculated_value` makes a
   Ruby value of it: a sum reads NULL as 0, an average of a whole number or
   a decimal is a BigDecimal, and everything else is what the column's type
   makes. With group, each group's value is made in the same way. Ruby
   decodes what one run saw. -/
namespace Sigfactory.ColumnAggregates

inductive Operation where
  | sum
  | average
  | minimum
  | maximum
  deriving DecidableEq

/-- The type of a column. `units` is a decimal with a precision and no
    scale, which Rails reads as an Integer; `enum` is an enum over whole
    numbers. -/
inductive Kind where
  | integer
  | decimal
  | units
  | float
  | string
  | boolean
  | datetime
  | date
  | enum
  deriving DecidableEq

/-- A relation made with none, one with no row, one whose rows hold nil in
    the column, and one where some row holds a value. -/
inductive Rows where
  | none
  | empty
  | nils
  | values
  deriving DecidableEq

inductive Value where
  | nothing
  | whole
  | big
  | float
  | text
  | bool
  | time
  | day
  | other
  deriving DecidableEq

/-- What the column's type makes of a value of the column. The type of an
    enum is taken away first, so its number stays a number. -/
def ofColumn : Kind → Value
  | .integer | .units | .enum => .whole
  | .decimal => .big
  | .float => .float
  | .string => .text
  | .boolean => .bool
  | .datetime => .time
  | .date => .day

/-- What the column's type makes of a number of the database. The types of
    times and dates leave a number as it is. -/
def ofNumber (number : Value) : Kind → Value
  | .datetime | .date => number
  | kind => ofColumn kind

/-- The database's value for the rows: NULL where no row has one. -/
def found : Rows → Bool
  | .values => true
  | _ => false

def gives : Operation → Kind → Rows → Value
  | .sum, _, .none => .whole
  | .sum, kind, rows => ofNumber (if found rows then .float else .whole) kind
  | .average, .integer, rows | .average, .decimal, rows | .average, .units, rows | .average, .enum, rows => if found rows then .big else .nothing
  | .average, kind, rows => if found rows then ofNumber .float kind else .nothing
  | _, kind, rows => if found rows then ofColumn kind else .nothing

/-- With group: a value for each group, and no entry where there is none. -/
def grouped (operation : Operation) (kind : Kind) (groups : List (Nat × Rows)) : List (Nat × Value) :=
  groups.map fun group => (group.1, gives operation kind group.2)

theorem sum_is_never_nil (kind : Kind) (rows : Rows) : gives .sum kind rows ≠ .nothing := by
  cases kind <;> cases rows <;> decide

/-- The others give nil exactly where no row has a value, on the relations
    of the model: one with an offset is none of them. -/
theorem the_rest_give_nil_for_no_value (operation : Operation) (kind : Kind) (rows : Rows) (h : operation ≠ .sum) :
    gives operation kind rows = .nothing ↔ found rows = false := by
  cases operation <;> cases kind <;> cases rows <;> simp_all [gives, found, ofColumn, ofNumber]

/-- A sum of a decimal column has two classes: this is why no one class is
    its type. -/
theorem sum_of_a_decimal_hangs_on_none : gives .sum .decimal .none = .whole ∧ gives .sum .decimal .empty = .big := ⟨rfl, rfl⟩

/-- A decimal with no scale has no BigDecimal but in an average. -/
theorem units_are_whole (operation : Operation) (rows : Rows) (h : operation ≠ .average) : gives operation .units rows ≠ .big := by
  cases operation <;> cases rows <;> simp_all [gives, found, ofColumn, ofNumber]

/-- An average of whole numbers is no whole number. -/
theorem average_of_whole_numbers (rows : Rows) : gives .average .integer rows = .big ∨ gives .average .integer rows = .nothing := by
  cases rows <;> simp [gives, found]

/-- A group gives what the rows of the group give by themselves. -/
theorem a_group_gives_its_own (operation : Operation) (kind : Kind) (groups : List (Nat × Rows)) :
    ∀ row ∈ grouped operation kind groups, ∃ group ∈ groups, row = (group.1, gives operation kind group.2) := by
  intro row h
  obtain ⟨group, member, same⟩ := List.mem_map.mp h
  exact ⟨group, member, same.symm⟩

/-- What the conformance saw: each call with what it gave. -/
def agrees (seen : List ((Operation × Kind × Rows) × Value)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = gives row.1.1 row.1.2.1 row.1.2.2))

theorem agrees_sound (seen : List ((Operation × Kind × Rows) × Value)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2 = gives row.1.1 row.1.2.1 row.1.2.2 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.ColumnAggregates
