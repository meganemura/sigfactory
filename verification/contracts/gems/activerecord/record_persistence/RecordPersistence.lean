/- What the methods that write a record give, for every application.

   `save` is Suppressor's (true for a suppressed class), around
   Transactions' `with_transaction_returning_status { super }`, which
   gives nil where a callback raises ActiveRecord::Rollback, around
   Validations' (false for a failed validation), around Persistence's
   `create_or_update`, whose `result != false` is false for a halted
   callback. `save!` is the same with `|| raise` and
   `raise_validation_error` in place of false. `update` is
   `assign_attributes` then `save`, `update!` then `save!`, `toggle!`
   ends in `update_attribute`'s `save(validate: false)`. `destroy!` is
   `destroy || _raise_record_not_destroyed`, and `destroy` gives the
   record it freezes, true while the record's own destroy callbacks run,
   or false or nil for a halted or rolled back callback. The counters
   and `toggle` end in `self`. With touch the bang counters run the
   touch callbacks, which may halt with false or skip the block with nil. `delete` ends in the record’s `freeze`,
   which returns `self`. `update_columns` ends in
   `affected_rows == 1`. `touch` gives nil inside `no_touching`, two
   nils in a list where `touch_later` put a touch off before, and else
   whether one row was written, or nil for a rollback.

   So `save`, `update`, and `toggle!` give a bool or nil and never raise
   for these outcomes (`save_is_bool_or_nil`), `save!` and `update!` give
   true or nil, or raise (`save_bang_is_true_or_nil`), and `destroy!`
   gives the record or true, or raises (`destroy_bang_is_record_or_true`).
   Ruby decodes the shipped types of one run. -/
namespace Sigfactory.RecordPersistence

/-- How a save goes: it writes the row, a validation fails, a callback
    halts, or a callback raises ActiveRecord::Rollback. -/
inductive Outcome where
  | written | invalid | halted | rolledBack
  deriving DecidableEq

/-- A call that returns a value, or raises. -/
inductive Ends (V : Type) where
  | returns (value : V)
  | raises

/-- `save`: none is nil. -/
def save (suppressed : Bool) (outcome : Outcome) : Ends (Option Bool) :=
  if suppressed then .returns (some true) else
  match outcome with
  | .written => .returns (some true)
  | .invalid | .halted => .returns (some false)
  | .rolledBack => .returns none

/-- `save!`: none is nil. -/
def saveBang (suppressed : Bool) (outcome : Outcome) : Ends (Option Bool) :=
  if suppressed then .returns (some true) else
  match outcome with
  | .written => .returns (some true)
  | .invalid | .halted => .raises
  | .rolledBack => .returns none

/-- `update`, `toggle!`: they give what `save` gives. -/
def update (suppressed : Bool) (outcome : Outcome) : Ends (Option Bool) := save suppressed outcome
/-- `update!`: it gives what `save!` gives. -/
def updateBang (suppressed : Bool) (outcome : Outcome) : Ends (Option Bool) := saveBang suppressed outcome

theorem save_is_bool_or_nil (suppressed : Bool) (outcome : Outcome) : ∃ value, update suppressed outcome = .returns value := by
  unfold update save
  split
  · exact ⟨_, rfl⟩
  · cases outcome <;> exact ⟨_, rfl⟩

theorem save_bang_is_true_or_nil (suppressed : Bool) (outcome : Outcome) (value : Option Bool)
    (h : updateBang suppressed outcome = .returns value) : value = some true ∨ value = none := by
  unfold updateBang saveBang at h
  split at h
  · cases h; exact .inl rfl
  · cases outcome <;> simp at h <;> first | (subst h; simp) | skip

/-- What `destroy` gives: the record it froze, true while the record's
    own destroy callbacks run it again, or false or nil. -/
inductive Destroyed where
  | frozen | again | halted | rolledBack

/-- What `destroy!` gives: whether it returned true rather than the
    record, or a raise. -/
def destroyBang : Destroyed → Ends Bool
  | .frozen => .returns false
  | .again => .returns true
  | .halted | .rolledBack => .raises

theorem destroy_bang_is_record_or_true (destroyed : Destroyed) (isTrue : Bool) (h : destroyBang destroyed = .returns isTrue) :
    (isTrue = false ∧ destroyed = .frozen) ∨ (isTrue = true ∧ destroyed = .again) := by
  cases destroyed <;> simp [destroyBang] at h <;> subst h <;> simp

/-- How a touch goes: `no_touching` names the class, a touch was put off
    before, and whether a callback raises ActiveRecord::Rollback. -/
structure Touching where
  off : Bool
  deferred : Bool
  rolledBack : Bool
  oneRow : Bool

/-- What `touch` gives. -/
inductive Touched where
  | bool (value : Bool) | nils | nil
  deriving DecidableEq

def touch (t : Touching) : Touched :=
  if t.off then .nil else
  if t.deferred then .nils else
  if t.rolledBack then .nil else .bool t.oneRow

/-- Every member of the shipped union is needed: some touch gives it. -/
theorem touch_needs_each_member :
    touch ⟨true, false, false, true⟩ = .nil ∧ touch ⟨false, true, false, true⟩ = .nils ∧
      touch ⟨false, false, false, true⟩ = .bool true ∧ touch ⟨false, false, false, false⟩ = .bool false := ⟨rfl, rfl, rfl, rfl⟩

/-- The result a shipped type writes. -/
inductive Result where
  | boolOrNil | trueOrNil | bool | record | recordOrFalseOrNil | recordOrTrue | recordOrBoolOrNil | boolOrNilsOrNil | void | other
  deriving DecidableEq

/-- The result the model gives each method, by its name. -/
def modelled : String → Result
  | "save" | "update" | "toggle!" => .boolOrNil
  | "save!" | "update!" => .trueOrNil
  | "update_columns" | "update_column" => .bool
  | "increment" | "decrement" | "toggle" | "delete" => .record
  | "increment!" | "decrement!" => .recordOrFalseOrNil
  | "destroy!" => .recordOrTrue
  | "destroy" => .recordOrBoolOrNil
  | "touch" => .boolOrNilsOrNil
  | "assign_attributes" => .void
  | _ => .other

/-- What the shipped types say, for each method: its result is the one
    the model gives, and every method of the contract is there. -/
def agrees (rows : List (String × Result)) : Bool :=
  rows.length = 17 && rows.all (fun (name, written) => decide (written = modelled name) && written != .other)

theorem agrees_sound (rows : List (String × Result)) (h : agrees rows = true) :
    ∀ row ∈ rows, row.2 = modelled row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact fun row hrow => (h.2 row hrow).1

end Sigfactory.RecordPersistence
