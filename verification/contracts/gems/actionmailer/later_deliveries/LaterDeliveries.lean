/- What deliver_later gives, for every application.

   A delivery whose message was read raises. Any other hands a job to its
   queue: it configures the mailer's job class, makes a job of it, and
   gives what the enqueue of that job gives. enqueue reads the job's own
   mark: the job where it is set, and false where it is not. A delivery
   with params goes the same way with another argument. So each call that
   returns gives the job or false: `gives_the_type`. Ruby decodes the
   observations of one run. -/
namespace Sigfactory.LaterDeliveries

/-- What a call gives. -/
inductive Val where
  | job
  | falseValue
  | other
  deriving DecidableEq

/-- How the enqueue of the delivery's job ends. An adapter that took the
    job gives any value of its own. -/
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

/-- A delivery: whether its message was read, and how its job ends. None
    stands for the error that a read message raises. -/
def deliverLater (messageRead : Bool) (e : Ending) : Option Val :=
  if messageRead then none else some (enqueue e)

/-- The values the type names. -/
def typed (v : Val) : Prop := v = .job ∨ v = .falseValue

theorem gives_the_type (messageRead : Bool) (e : Ending) (v : Val)
    (h : deliverLater messageRead e = some v) : typed v := by
  cases messageRead <;> cases e <;>
    simp [deliverLater, enqueue, marked, typed] at h ⊢ <;> simp [← h]

/-- What the conformance saw: each ending with the value its call gave. -/
def agrees (seen : List (Ending × Val)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = enqueue row.1))

theorem agrees_sound (seen : List (Ending × Val)) (h : agrees seen = true) :
    ∀ row ∈ seen, deliverLater false row.1 = some row.2 ∧ typed row.2 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row held
  have same := h.2 row held
  refine ⟨by simp [deliverLater, same], ?_⟩
  exact gives_the_type false row.1 row.2 (by simp [deliverLater, same])

end Sigfactory.LaterDeliveries
