/- What a table that keeps what it made gives, for every application.

   The key generators, the verifiers, and the keys are each kept in a table
   that one def reads with `table[key] ||= made`. So a read gives what the
   table holds for the key, or what the def makes, which it then holds. When
   nothing else writes the table, everything it holds was made there, and
   every read gives an object of the class the def makes.
   `a_write_breaks_it` shows that the second half needs the first: a table
   that other code writes gives back what was written. Ruby decodes the
   observations of one run. -/
namespace Sigfactory.ApplicationKeys

variable {Key Value : Type}

/-- A table, the last write of a key first. -/
abbrev Table (Key Value : Type) := List (Key × Value)

/-- `table[key] ||= made`: the value and the table after. -/
def keep [DecidableEq Key] (made : Key → Value) (table : Table Key Value) (key : Key) : Value × Table Key Value :=
  match table.lookup key with
  | some value => (value, table)
  | none => (made key, (key, made key) :: table)

/-- Every value of the table has the property. -/
def holds (good : Value → Prop) (table : Table Key Value) : Prop := ∀ row ∈ table, good row.2

theorem lookup_is_a_row [DecidableEq Key] (table : Table Key Value) (key : Key) (value : Value)
    (h : table.lookup key = some value) : ∃ name, (name, value) ∈ table := by
  induction table with
  | nil => simp at h
  | cons row rest ih =>
    obtain ⟨name, held⟩ := row
    simp only [List.lookup] at h
    split at h
    · exact ⟨name, by simp_all⟩
    · obtain ⟨other, found⟩ := ih h
      exact ⟨other, List.mem_cons_of_mem _ found⟩

/-- A read gives a good value and leaves the table good, where the def
    makes only good ones and the table held only good ones. -/
theorem keep_gives_what_the_def_makes [DecidableEq Key] (good : Value → Prop) (made : Key → Value)
    (makes : ∀ key, good (made key)) (table : Table Key Value) (before : holds good table) (key : Key) :
    good (keep made table key).1 ∧ holds good (keep made table key).2 := by
  unfold keep
  cases h : table.lookup key with
  | some value =>
    obtain ⟨name, found⟩ := lookup_is_a_row table key value h
    exact ⟨before _ found, before⟩
  | none =>
    refine ⟨makes key, ?_⟩
    intro row member
    cases member with
    | head => exact makes key
    | tail _ rest => exact before row rest

/-- Any number of reads from an empty table keeps it good, so no order of
    the reads matters. -/
theorem reads_keep_the_table_good [DecidableEq Key] (good : Value → Prop) (made : Key → Value)
    (makes : ∀ key, good (made key)) (keys : List Key) (table : Table Key Value) (before : holds good table) :
    holds good (keys.foldl (fun held key => (keep made held key).2) table) := by
  exact List.foldlRecOn (motive := holds good) keys (fun t key => (keep made t key).2) before
    (fun t held key _ => (keep_gives_what_the_def_makes good made makes t held key).2)

/-- A second read gives the same value. -/
theorem a_second_read_gives_the_same [DecidableEq Key] (made : Key → Value) (table : Table Key Value) (key : Key) :
    (keep made (keep made table key).2 key).1 = (keep made table key).1 := by
  unfold keep
  cases h : table.lookup key with
  | some value => simp [h]
  | none => simp

/-- Code that writes the table decides what a read gives. -/
theorem a_write_breaks_it : (keep (fun _ : Nat => "verifier") [(0, "integer")] 0).1 = "integer" := by decide

/-- What the conformance saw: each read gave an object of the class its def
    makes, and the same one twice, and a written table gave what was
    written. -/
def agrees (classes : List String) (rows : List (String × Bool)) (written : String × Bool) : Bool :=
  decide (rows = classes.map (fun name => (name, true))) && decide (written = ("Integer", true))

theorem agrees_sound (classes : List String) (rows : List (String × Bool)) (written : String × Bool)
    (h : agrees classes rows written = true) :
    rows = classes.map (fun name => (name, true)) ∧ written = ("Integer", true) := by
  simp only [agrees, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h

end Sigfactory.ApplicationKeys
