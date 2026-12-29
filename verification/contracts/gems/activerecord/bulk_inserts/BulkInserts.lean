/- What insert_all and upsert_all give, for every table and all rows.

   Both write their rows with one statement. The table has a key, and a
   row whose key is there already is a conflict: insert_all says
   `ON CONFLICT DO NOTHING` and upsert_all `DO UPDATE`. The result holds a
   row for each row that was written (`RETURNING`), so it is a list and no
   count. A name in the first row that is no attribute, and a row with
   other columns than the first, timestamps aside, raise before a statement runs. Ruby decodes what one run saw. -/
namespace Sigfactory.BulkInserts

/-- A row of the table: its key and its label. -/
abbrev Row := Nat × Nat

/-- The names that the rows are written with: columns of the table, a name
    in the first row that is no attribute, or other columns in a row than in the first. -/
inductive Names where
  | known
  | unknown
  | uneven
  deriving DecidableEq

inductive Result where
  /-- An ActiveRecord::Result, by the keys of its rows. -/
  | rows (keys : List Nat)
  | noColumn
  | uneven
  | other
  deriving DecidableEq

def holds (table : List Row) (key : Nat) : Bool := table.any fun row => row.1 == key

/-- `ON CONFLICT DO NOTHING`. -/
def insert : List Row → List Row → List Nat × List Row
  | table, [] => ([], table)
  | table, row :: rest =>
    if holds table row.1 then insert table rest
    else let (keys, after) := insert (table ++ [row]) rest; (row.1 :: keys, after)

/-- `ON CONFLICT DO UPDATE`. -/
def upsert : List Row → List Row → List Nat × List Row
  | table, [] => ([], table)
  | table, row :: rest =>
    let written := if holds table row.1 then table.map fun old => if old.1 == row.1 then row else old else table ++ [row]
    let (keys, after) := upsert written rest
    (row.1 :: keys, after)

/-- A call: whether it is insert_all, the names, and the rows. -/
abbrev Call := Bool × Names × List Row

def gives (table : List Row) : Call → Result × List Row
  | (_, _, []) => (.rows [], table)
  | (_, .unknown, _ :: _) => (.noColumn, table)
  | (_, .uneven, _ :: _) => (.uneven, table)
  | (skips, .known, rows) => let (keys, after) := if skips then insert table rows else upsert table rows; (.rows keys, after)

/-- Rows with a name that is no column give no result and change nothing. -/
theorem unknown_names_change_nothing (table : List Row) (skips : Bool) (row : Row) (rest : List Row) :
    gives table (skips, .unknown, row :: rest) = (.noColumn, table) := rfl

/-- insert_all keeps every row that was there, as it was. -/
theorem insert_keeps_the_rows (table rows : List Row) : ∀ row ∈ table, row ∈ (insert table rows).2 := by
  induction rows generalizing table with
  | nil => intro row h; exact h
  | cons first rest ih =>
    intro row h
    unfold insert
    split
    · exact ih table row h
    · exact ih (table ++ [first]) row (List.mem_append_left _ h)

/-- Its result has no more rows than it was given. -/
theorem insert_gives_at_most_the_rows (table rows : List Row) : (insert table rows).1.length ≤ rows.length := by
  induction rows generalizing table with
  | nil => simp [insert]
  | cons first rest ih =>
    unfold insert
    split
    · exact Nat.le_succ_of_le (ih table)
    · simpa using ih (table ++ [first])

/-- The result of insert_all is as long as the table grew. -/
theorem insert_grows_by_its_result (table rows : List Row) : (insert table rows).2.length = table.length + (insert table rows).1.length := by
  induction rows generalizing table with
  | nil => simp [insert]
  | cons first rest ih =>
    unfold insert
    split
    · exact ih table
    · have grown := ih (table ++ [first]); simp at grown ⊢; omega

/-- upsert_all gives a row for each row it was given. A row of the model
    has a label beside its key; one with the key alone has nothing to write
    over, and is left out as in insert_all. -/
theorem upsert_gives_every_row (table rows : List Row) : (upsert table rows).1 = rows.map (·.1) := by
  induction rows generalizing table with
  | nil => rfl
  | cons first rest ih => simp [upsert, ih]

/-- What the conformance saw: each call with its result and the table after it. -/
def agrees (table : List Row) (seen : List (Call × Result × List Row)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = gives table row.1))

theorem agrees_sound (table : List Row) (seen : List (Call × Result × List Row)) (h : agrees table seen = true) :
    ∀ row ∈ seen, row.2 = gives table row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.BulkInserts
