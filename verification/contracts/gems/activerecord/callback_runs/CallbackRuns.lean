/- The callbacks around a create, an update, and a destroy of a record.

   Each write has its callbacks in one order, with the write and the commit
   between them. A callback gives false or anything else, and the chain
   drops the value. A callback that throws :abort in front of the write
   stops all that follows it, and the call gives false. Behind the write
   nothing catches the throw: it raises through the call, and where the
   transaction is still open the row goes with it. Ruby decodes what one
   run saw. -/
namespace Sigfactory.CallbackRuns

inductive Hook where
  | beforeValidation
  | beforeSave
  | beforeCreate
  | beforeUpdate
  | beforeDestroy
  | afterCreate
  | afterUpdate
  | afterSave
  | afterDestroy
  | afterCreateCommit
  | afterUpdateCommit
  | afterDestroyCommit
  deriving DecidableEq

/-- How a callback is written. -/
inductive Form where
  | method
  | block
  | blockWithParameter
  deriving DecidableEq

inductive Receiver where
  | record
  | other
  deriving DecidableEq

/-- The chain sends the method to the record, and runs a block with
    `instance_exec` on it. -/
def receiver : Hook → Form → Receiver
  | _, _ => .record

inductive Write where
  | create
  | update
  | destroy
  deriving DecidableEq

/-- The callbacks in front of the write. -/
def before : Write → List Hook
  | .create => [.beforeValidation, .beforeSave, .beforeCreate]
  | .update => [.beforeValidation, .beforeSave, .beforeUpdate]
  | .destroy => [.beforeDestroy]

/-- The callbacks behind the write, in its transaction. -/
def inside : Write → List Hook
  | .create => [.afterCreate, .afterSave]
  | .update => [.afterUpdate, .afterSave]
  | .destroy => [.afterDestroy]

/-- The callbacks behind the commit. -/
def committed : Write → List Hook
  | .create => [.afterCreateCommit]
  | .update => [.afterUpdateCommit]
  | .destroy => [.afterDestroyCommit]

inductive Gave where
  | done
  | refused
  | raised
  deriving DecidableEq

/-- What a callback does: whether it throws :abort, and the value that it
    gives where it does not. -/
structure Does where
  aborts : Bool
  value : Bool

/-- The callbacks of a phase that ran, and whether one of them aborted. -/
def phase (does : Hook → Does) : List Hook → List Hook × Bool
  | [] => ([], false)
  | hook :: rest =>
    if (does hook).aborts then ([hook], true)
    else let (ran, stopped) := phase does rest; (hook :: ran, stopped)

/-- What ran, whether the row was written for good, and what the call gave. -/
def run (write : Write) (does : Hook → Does) : List Hook × Bool × Gave :=
  let (first, stopped) := phase does (before write)
  if stopped then (first, false, .refused)
  else
    let (second, thrown) := phase does (inside write)
    if thrown then (first ++ second, false, .raised)
    else
      let (third, late) := phase does (committed write)
      (first ++ second ++ third, true, if late then .raised else .done)

theorem phase_drops_the_value (does : Hook → Does) (value : Hook → Bool) (hooks : List Hook) :
    phase (fun hook => { does hook with value := value hook }) hooks = phase does hooks := by
  induction hooks with
  | nil => rfl
  | cons hook rest ih => simp only [phase, ih]

/-- What a callback gives, false included, decides nothing. -/
theorem false_stops_nothing (write : Write) (does : Hook → Does) (value : Hook → Bool) :
    run write (fun hook => { does hook with value := value hook }) = run write does := by
  simp only [run, phase_drops_the_value]

/-- The call gives false only where the row was not written. -/
theorem false_means_not_written (write : Write) (does : Hook → Does) (h : (run write does).2.2 = .refused) : (run write does).2.1 = false := by
  unfold run at h ⊢
  dsimp only at h ⊢
  split
  · rfl
  · rename_i first
    rw [ite_eq_right first] at h
    split
    · rfl
    · rename_i second
      rw [ite_eq_right second] at h
      split at h <;> cases h

theorem phase_stays_inside (does : Hook → Does) (hooks : List Hook) : ∀ hook ∈ (phase does hooks).1, hook ∈ hooks := by
  induction hooks with
  | nil => intro _ h; exact h
  | cons first rest ih =>
    intro hook member
    unfold phase at member
    split at member
    · simp only [List.mem_singleton] at member; exact member ▸ List.mem_cons_self
    · rcases List.mem_cons.1 member with same | later
      · exact same ▸ List.mem_cons_self
      · exact List.mem_cons_of_mem _ (ih hook later)

/-- A _commit callback runs only where the row was written for good, and
    only behind a write of its own kind. -/
theorem a_commit_callback_follows_its_own_commit (write kind : Write) (does : Hook → Does) (hook : Hook)
    (its : hook ∈ committed kind) (ran : hook ∈ (run write does).1) : (run write does).2.1 = true ∧ write = kind := by
  have apart : hook ∉ before write ∧ hook ∉ inside write := by
    cases kind <;> cases write <;> simp only [committed, List.mem_singleton] at its <;> subst its <;> decide
  unfold run at ran ⊢
  dsimp only at ran ⊢
  split
  · rename_i stopped
    rw [ite_eq_left stopped] at ran
    exact absurd (phase_stays_inside does _ hook ran) apart.1
  · rename_i first
    rw [ite_eq_right first] at ran
    split
    · rename_i thrown
      rw [ite_eq_left thrown] at ran
      rcases List.mem_append.1 ran with early | late
      · exact absurd (phase_stays_inside does _ hook early) apart.1
      · exact absurd (phase_stays_inside does _ hook late) apart.2
    · rename_i second
      rw [ite_eq_right second] at ran
      refine ⟨rfl, ?_⟩
      rcases List.mem_append.1 ran with early | late
      · rcases List.mem_append.1 early with one | two
        · exact absurd (phase_stays_inside does _ hook one) apart.1
        · exact absurd (phase_stays_inside does _ hook two) apart.2
      · have there := phase_stays_inside does _ hook late
        cases kind <;> cases write <;> simp only [committed, List.mem_singleton] at its there <;> subst its <;> first | rfl | cases there

/-- What the conformance saw of self, by the callback and its form. -/
def runsOn (seen : List (Hook × Form × Receiver)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2.2 = receiver row.1 row.2.1)

theorem runs_on_the_record (seen : List (Hook × Form × Receiver)) (h : runsOn seen = true) : ∀ row ∈ seen, row.2.2 = .record := by
  simp only [runsOn, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

/-- Every callback gives a true value but the odd one, which throws :abort
    or gives false. -/
def doing : Option (Hook × Bool) → Hook → Does
  | none, _ => ⟨false, true⟩
  | some (odd, aborts), hook => if hook = odd then ⟨aborts, false⟩ else ⟨false, true⟩

/-- What the conformance saw: the write, the odd callback, the callbacks
    that ran, whether the row was written, and what the call gave. -/
def agrees (seen : List (Write × Option (Hook × Bool) × List Hook × Bool × Gave)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2.2 = run row.1 (doing row.2.1))

theorem agrees_sound (seen : List (Write × Option (Hook × Bool) × List Hook × Bool × Gave)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2.2 = run row.1 (doing row.2.1) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.CallbackRuns
