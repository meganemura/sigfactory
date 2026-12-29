-- Batch iteration of a relation's records: find_in_batches yields each
-- batch as an array of records and find_each yields the records of every
-- batch one by one; with a block both return nil, and without one they
-- give an enumerator of what the block would take. The contract writes
-- find_each and find_in_batches of a model's relation and collection
-- from this, so the checker below holds the written overloads to it.
-- Without a block in_batches gives a BatchEnumerator, whose delete_all and
-- update_all run the call on each batch and add up the counts; the last
-- section says that the sum is the count of all rows, for plain batches,
-- which the README spells out.
namespace Sigfactory.RelationBatches

/-- The records find_each yields: those of every batch, in order. -/
def eachRecord {α : Type} (batches : List (List α)) : List α := batches.flatten

/-- find_each yields every record that find_in_batches yields in a batch. -/
theorem each_yields_the_records_of_the_batches {α : Type} (batches : List (List α)) (record : α) :
    record ∈ eachRecord batches ↔ ∃ batch ∈ batches, record ∈ batch := by
  simp [eachRecord, List.mem_flatten]

/-- The two methods: find_each yields a record, find_in_batches an
array of them. -/
inductive Method where
  | each
  | inBatches
  deriving DecidableEq

/-- What a block takes: a record of a class, an array of them, or a type
written another way. -/
inductive Shape where
  | record (name : String)
  | array (name : String)
  | other (text : String)
  deriving DecidableEq

/-- What one written overload returns: nil, an enumerator of a shape over
nil, or a type written another way. -/
inductive Result where
  | nothing
  | enumerator (shape : Shape)
  | other (text : String)
  deriving DecidableEq

/-- The keywords both methods take, each untyped, in the order of the def. -/
def options : List String :=
  ["start: untyped", "finish: untyped", "batch_size: untyped", "error_on_ignore: untyped", "cursor: untyped", "order: untyped"]

/-- What the block of a method takes for a model's records. -/
def yielded : Method → String → Shape
  | .each, model => .record model
  | .inBatches, model => .array model

/-- The overloads batching gives a model's rows: with a block, the
records or their arrays yielded and nil returned; without one, the
enumerator of what the block would take. -/
def written (method : Method) (model : String) : List (List String × Option Shape × Result) :=
  [(options, some (yielded method model), .nothing), (options, none, .enumerator (yielded method model))]

/-- Whether the written overloads of a method are the two that batching
gives, in order. -/
def batches (method : Method) (model : String) (overloads : List (List String × Option Shape × Result)) : Bool :=
  overloads == written method model

/-- An overload with a block that passes the check returns nil and its
block takes what the method yields. -/
theorem the_block_form_returns_nil (method : Method) (model : String)
    (overloads : List (List String × Option Shape × Result)) (checked : batches method model overloads = true) :
    overloads.head? = some (options, some (yielded method model), .nothing) := by
  simp [batches] at checked
  simp [checked, written]

/-- find_in_batches does not pass as find_each: the block takes an array. -/
theorem an_array_is_no_record (model : String) :
    batches .each model (written .inBatches model) = false := by
  simp [batches, written, yielded]

/-- An overload left out does not pass. -/
theorem one_overload_is_refused (method : Method) (model : String) (overload : List String × Option Shape × Result) :
    batches method model [overload] = false := by
  simp [batches, written]

/-- The batches of `size` that `in_batches` makes of the rows of a plain
relation: one table, `where` and `limit` alone, not loaded, and no option but
`of:`. Of any other the model says nothing. A size of 0 gives no batch. The
number of steps is bounded by the rows, since each batch takes one or more. -/
def slices {α : Type} (size : Nat) : Nat → List α → List (List α)
  | 0, _ | _, [] => []
  | steps + 1, row :: rest => if size = 0 then [] else (row :: rest.take (size - 1)) :: slices size steps (rest.drop (size - 1))

/-- `sum(&:delete_all)` and `sum { |batch| batch.update_all(...) }`: each
batch gives the count of its rows, an Integer, and `sum` starts at 0. -/
def summed_counts {α : Type} (batches : List (List α)) : Nat := (batches.map List.length).foldl (· + ·) 0

theorem counts_from {α : Type} (batches : List (List α)) (start : Nat) :
    (batches.map List.length).foldl (· + ·) start = start + batches.flatten.length := by
  induction batches generalizing start with
  | nil => simp
  | cons batch rest ih => simp only [List.map_cons, List.foldl_cons, ih, List.flatten_cons, List.length_append]; omega

/-- The batches of one row or more hold every row once, in order. -/
theorem slices_hold_the_rows {α : Type} (size steps : Nat) (rows : List α) (some : size ≠ 0) (enough : rows.length ≤ steps) :
    (slices size steps rows).flatten = rows := by
  induction steps generalizing rows with
  | zero => cases rows with
    | nil => rfl
    | cons _ _ => simp at enough
  | succ steps ih => cases rows with
    | nil => rfl
    | cons row rest =>
      have fits : (rest.drop (size - 1)).length ≤ steps := by simp at enough ⊢; omega
      simp [slices, some, ih _ fits]

/-- So for plain batches the sum over the batches is the count of the
rows, whatever the size of a batch is, from 1 on, and 0 where there is no row. -/
theorem the_sum_is_the_count {α : Type} (size : Nat) (rows : List α) (some : size ≠ 0) :
    summed_counts (slices size rows.length rows) = rows.length := by
  simp [summed_counts, counts_from, slices_hold_the_rows size rows.length rows some (Nat.le_refl _)]

/-- What the conformance saw: the rows, the size of a batch, and the count.
Each size is 1 or more. -/
def summed (seen : List (Nat × Nat × Nat)) : Bool :=
  !seen.isEmpty && seen.all fun row => row.2.1 != 0 && row.2.2 == summed_counts (slices row.2.1 row.1 (List.replicate row.1 ()))

theorem summed_sound (seen : List (Nat × Nat × Nat)) (h : summed seen = true) : ∀ row ∈ seen, row.2.2 = row.1 := by
  simp only [summed, Bool.and_eq_true, List.all_eq_true, beq_iff_eq, bne_iff_ne] at h
  intro row member
  have counted := the_sum_is_the_count row.2.1 (List.replicate row.1 ()) (h.2 row member).1
  rw [List.length_replicate] at counted
  rw [(h.2 row member).2, counted]

end Sigfactory.RelationBatches
