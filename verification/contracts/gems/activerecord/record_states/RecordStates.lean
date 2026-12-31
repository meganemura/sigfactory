/- What a record answers about its own state, for every application.

   Five variables hold it. Each def of Active Record that writes one puts
   true or false there, or copies what the same variables of a record held
   before: `becomes` copies them to the new object, and a rollback puts
   back what `remember_transaction_record_state` kept.

   So while only Active Record writes them, every question gives true or
   false after any sequence of steps (`library_keeps_them_bools`,
   `every_question_gives_a_bool`). `persisted?` needs both flags to
   hold booleans (`persisted_gives_a_bool`). A write of
   another value from outside breaks the others
   (`an_outside_write_breaks_it`). Ruby decodes the observations of one
   run. -/
namespace Sigfactory.RecordStates

/-- What a variable can hold: true, false, or any other value, which is
    truthy or not. -/
inductive Value where
  | bool (b : Bool)
  | other (truthy : Bool)
  deriving DecidableEq

def Value.isBool : Value → Bool
  | .bool _ => true
  | .other _ => false

def Value.truthy : Value → Bool
  | .bool b => b
  | .other t => t

structure State where
  newRecord : Value
  destroyed : Value
  previouslyNew : Value
  readonly : Value
  marked : Value
  deriving DecidableEq

/-- The steps of the library that write the variables. -/
inductive Step where
  | initialize
  | read
  | dup
  | reload
  | create
  | update
  | delete
  | readonly
  | mark
  /-- `becomes`: a new object with the four variables it copies. -/
  | becomes
  /-- A rollback of the steps before it, to the state the transaction kept. -/
  | rollback (kept : State)

def Good (s : State) : Prop :=
  s.newRecord.isBool ∧ s.destroyed.isBool ∧ s.previouslyNew.isBool ∧ s.readonly.isBool ∧ s.marked.isBool

/-- A rollback puts back a state that the same record had. -/
def Kept : Step → Prop
  | .rollback kept => Good kept
  | _ => True

def after (s : State) : Step → State
  | .initialize => ⟨.bool true, .bool false, .bool false, .bool false, .bool false⟩
  | .read => ⟨.bool false, .bool false, .bool false, .bool false, .bool false⟩
  | .dup => { s with newRecord := .bool true, destroyed := .bool false, previouslyNew := .bool false }
  | .reload => { s with newRecord := .bool false, previouslyNew := .bool false, marked := .bool false }
  | .create => { s with newRecord := .bool false, previouslyNew := .bool true }
  | .update => { s with previouslyNew := .bool false }
  | .delete => { s with destroyed := .bool true, previouslyNew := .bool false }
  | .readonly => { s with readonly := .bool true }
  | .mark => { s with marked := .bool true }
  | .becomes => { s with readonly := .bool false }
  | .rollback kept => { s with newRecord := kept.newRecord, destroyed := kept.destroyed, previouslyNew := kept.previouslyNew }

def run (steps : List Step) (s : State) : State := steps.foldl after s

theorem after_keeps_good (s : State) (step : Step) (h : Good s) (k : Kept step) : Good (after s step) := by
  unfold Good at *
  cases step <;> simp_all [after, Value.isBool, Kept, Good]

/-- While only the library writes the variables, each holds a bool. -/
theorem library_keeps_them_bools (steps : List Step) (s : State) (h : Good s) (k : ∀ step ∈ steps, Kept step) : Good (run steps s) := by
  exact List.foldlRecOn (motive := Good) steps after h
    (fun t before step member => after_keeps_good t step before (k step member))

/-- A boolean has Ruby's usual negation. Outside the invariant, model the
    counterexample where a foreign object's ! returns a truthy non-boolean. -/
def negateFlag : Value → Value
  | .bool b => .bool (!b)
  | .other _ => .other true

/-- Ruby sends ! to the value selected by ||. -/
def persisted (s : State) : Value :=
  negateFlag (if s.newRecord.truthy then s.newRecord else s.destroyed)

/-- `previously_persisted?`: `!new_record? && destroyed?`. -/
def previouslyPersisted (s : State) : Value := if s.newRecord.truthy then .bool false else s.destroyed

/-- The seven questions, in the order the conformance asks them. -/
def answers (s : State) : List Value :=
  [s.newRecord, s.destroyed, s.previouslyNew, s.readonly, s.marked, persisted s, previouslyPersisted s]

theorem persisted_gives_a_bool (s : State) (hn : s.newRecord.isBool = true)
    (hd : s.destroyed.isBool = true) : (persisted s).isBool = true := by
  have neg (v : Value) (h : v.isBool = true) : (negateFlag v).isBool = true := by
    cases v <;> simp_all [Value.isBool, negateFlag]
  unfold persisted
  split
  · exact neg _ hn
  · exact neg _ hd

theorem foreign_negation_breaks_persisted (s : State) :
    (persisted { s with newRecord := .other true }).isBool = false := rfl

/-- Every question gives true or false while each variable holds one. -/
theorem every_question_gives_a_bool (s : State) (h : Good s) : ∀ value ∈ answers s, value.isBool = true := by
  obtain ⟨hn, hd, hp, hr, hm⟩ := h
  intro value member
  simp only [answers, List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl | rfl | rfl | rfl | rfl
  · exact hn
  · exact hd
  · exact hp
  · exact hr
  · exact hm
  · exact persisted_gives_a_bool s hn hd
  · unfold previouslyPersisted
    split
    · rfl
    · exact hd

/-- Another value written from outside is what a question gives. -/
theorem an_outside_write_breaks_it (s : State) (truthy : Bool) :
    ∃ value ∈ answers { s with newRecord := .other truthy }, value.isBool = false :=
  ⟨.other truthy, by simp [answers], rfl⟩

/-- The state before anything ran, which `initialize` and `read` replace. -/
def none : State := ⟨.other false, .other false, .other false, .other false, .other false⟩

/-- The steps behind each name the conformance gives. -/
def stepsOf : String → Option (List Step)
  | "new" => some [.initialize]
  | "saved" => some [.initialize, .create]
  | "updated" => some [.initialize, .create, .update]
  | "read" => some [.read]
  | "dup" => some [.initialize, .create, .update, .dup]
  | "reloaded" => some [.initialize, .create, .update, .reload]
  | "becomes" => some [.initialize, .create, .update, .reload, .becomes]
  | "rolled back" => some [.initialize, .create, .rollback (after none .initialize)]
  | "marked" => some [.read, .mark]
  | "readonly" => some [.read, .readonly]
  | "deleted" => some [.initialize, .create, .delete]
  | "destroyed" => some [.initialize, .create, .delete]
  | "from yaml" => some [.initialize]
  | _ => .none

/-- What the run saw at each step is what the model gives there, and each
    written signature returns bool. -/
def agrees (seen : List (String × List Bool)) (written : List String) : Bool :=
  !seen.isEmpty &&
  seen.all (fun (name, gave) => (stepsOf name).any fun steps => decide (answers (run steps none) = gave.map .bool)) &&
  decide (written = List.replicate 7 "bool")

theorem agrees_sound (seen : List (String × List Bool)) (written : List String) (h : agrees seen written = true) :
    (∀ row ∈ seen, ∃ steps, stepsOf row.1 = some steps ∧ answers (run steps none) = row.2.map .bool) ∧
      written = List.replicate 7 "bool" := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  refine ⟨fun row member => ?_, h.2⟩
  have held := h.1.2 row member
  cases found : stepsOf row.1 with
  | none => simp [found] at held
  | some steps => exact ⟨steps, rfl, by simpa [found] using held⟩

end Sigfactory.RecordStates
