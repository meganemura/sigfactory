/- What `perform_now` gives, by how the job ended, and the queue that
   `queue_as` names, for every value, prefix, and default.

   `perform_now` runs `perform` inside the perform callbacks. A callback
   that throws :abort ends them with false. An error goes to the handlers
   of `rescue_from`, `retry_on`, and `discard_on`: where one takes it, the
   call gives the error, and else it raises. Ruby decodes what one run
   saw. -/
namespace Sigfactory.PerformedJobs

/-- How a run of the job ended. -/
inductive Ending (Value : Type) where
  | gives (value : Value)
  | halted
  | error (handled : Bool)
  deriving DecidableEq

/-- What the call gave. -/
inductive Gave (Value : Type) where
  | value (value : Value)
  | false
  | error
  | raised
  deriving DecidableEq

def performNow {Value : Type} : Ending Value → Gave Value
  | .gives value => .value value
  | .halted => .false
  | .error true => .error
  | .error Bool.false => .raised

/-- The value of `perform` alone says what the call gives only where no
    callback halts the job and no handler takes an error. -/
theorem gives_a_value_of_perform {Value : Type} (ending : Ending Value) (value : Value) :
    performNow ending = .value value ↔ ending = .gives value := by
  cases ending with
  | gives given => simp [performNow]
  | halted => simp [performNow]
  | error handled => cases handled <;> simp [performNow]

/-- `queue_as` keeps the name, or a block whose value stands for it. No
    name stands for the default one, and a prefix goes in front of either. -/
def queueOf {Name : Type} (default : Name) (behind : Bool) (asked : Option Name) : Bool × Name :=
  (behind, asked.getD default)

/-- A name and a block that gives it send the job to one queue, so does the
    default name written out. -/
theorem the_default_written_out {Name : Type} (default : Name) (behind : Bool) :
    queueOf default behind (some default) = queueOf default behind none := rfl

inductive Value where
  | value
  | nothing
  deriving DecidableEq

inductive Name where
  | default
  | mail
  deriving DecidableEq

inductive Receiver where
  | job
  | other
  deriving DecidableEq

/-- What the conformance saw of perform_now. -/
def performs (seen : List (Ending Value × Gave Value)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2 = performNow row.1)

theorem performs_sound (seen : List (Ending Value × Gave Value)) (h : performs seen = true) : ∀ row ∈ seen, row.2 = performNow row.1 := by
  simp only [performs, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

/-- What the conformance saw of the queues: whether a prefix stood, the
    name that was given, and whether the queue had the prefix, with its
    name. -/
def queues (seen : List (Bool × Option Name × Bool × Name)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2.2 = queueOf .default row.1 row.2.1)

theorem queues_sound (seen : List (Bool × Option Name × Bool × Name)) (h : queues seen = true) :
    ∀ row ∈ seen, row.2.2 = queueOf .default row.1 row.2.1 := by
  simp only [queues, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

/-- `instance_exec` runs the block of queue_as with the job as self. -/
def blockRunsOn (seen : Receiver) : Bool := decide (seen = .job)

end Sigfactory.PerformedJobs
