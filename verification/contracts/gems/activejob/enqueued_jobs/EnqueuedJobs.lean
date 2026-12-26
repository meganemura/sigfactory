/- What enqueue gives, for every application.

   enqueue clears the job's mark, runs the enqueue callbacks around the
   adapter's call, and then reads the mark: the job itself where it is
   set, and false where it is not. The adapter's call sets the mark, an
   EnqueueError and a callback that halts leave it cleared, and a job
   that waits for a commit is marked before it waits. perform_later
   gives what the enqueue of its job gives, so each call gives the job or
   false: `gives_the_type`. Ruby decodes the observations of one run. -/
namespace Sigfactory.EnqueuedJobs

/-- What a call gives. -/
inductive Val where
  | job
  | falseValue
  | other
  deriving DecidableEq

/-- How the enqueue of one job ends. An adapter that took the job gives
    any value of its own. -/
inductive Ending where
  | taken
  | refused
  | halted
  | held
  deriving DecidableEq

/-- Whether the job is marked as enqueued when enqueue reads the mark. -/
def marked : Ending → Bool
  | .taken => true
  | .refused => false
  | .halted => false
  | .held => true

def enqueue (e : Ending) : Val := if marked e then .job else .falseValue

/-- The values the type names. -/
def typed (v : Val) : Prop := v = .job ∨ v = .falseValue

theorem gives_the_type (e : Ending) : typed (enqueue e) := by
  cases e <;> simp [enqueue, marked, typed]

/-- What the conformance saw: each ending with the value its call gave. -/
def agrees (seen : List (Ending × Val)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = enqueue row.1))

theorem agrees_sound (seen : List (Ending × Val)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2 = enqueue row.1 ∧ typed row.2 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row held
  exact ⟨h.2 row held, h.2 row held ▸ gives_the_type row.1⟩

end Sigfactory.EnqueuedJobs
