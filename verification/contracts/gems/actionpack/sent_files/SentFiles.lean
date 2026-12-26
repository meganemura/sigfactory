/- What a controller's send_file gives when it returns, for every
   application.

   Three defs run: the instrumented one gives what its block gave, which is
   what data streaming's gave, which is what the response's gave, and that
   one ends by assigning the body it just made. Each may raise first. So a
   call that returns gives the body the response made for this call, and
   the response streams that object. Ruby decodes the observations of one
   run. -/
namespace Sigfactory.SentFiles

/-- How a call ends. A body is a number for its identity. -/
inductive Outcome where
  | returns (body : Nat)
  | raises
  deriving DecidableEq

/-- The response's send_file: `made` is the body `FileBody.new` gives. The
    second part is what the response streams after. -/
def respond (stops : Bool) (made : Nat) (before : Option Nat) : Outcome × Option Nat :=
  if stops then (.raises, before) else (.returns made, some made)

/-- A def that runs code which may raise, and then gives what the next
    def gave. -/
def forward (stops : Bool) (before : Option Nat) (next : Outcome × Option Nat) : Outcome × Option Nat :=
  if stops then (.raises, before) else next

def sendFile (instrument stream response : Bool) (made : Nat) (before : Option Nat) : Outcome × Option Nat :=
  forward instrument before (forward stream before (respond response made before))

/-- A call that returns gives the body made for it, and the response
    streams that body. -/
theorem a_return_is_the_body (instrument stream response : Bool) (made body : Nat) (before after : Option Nat)
    (h : sendFile instrument stream response made before = (.returns body, after)) :
    body = made ∧ after = some made := by
  cases instrument <;> cases stream <;> cases response <;>
    simp [sendFile, forward, respond] at h
  exact ⟨h.1.symm, h.2.symm⟩

/-- A call that a check stops gives no value, so it breaks no type. -/
theorem a_missing_file_raises (instrument response : Bool) (made : Nat) (before : Option Nat) :
    (sendFile instrument true response made before).1 = .raises := by
  cases instrument <;> rfl

/-- What the conformance saw: each call that returned gave an object of the
    class, the one the response streams, and the missing file raised. -/
def agrees (body : String) (returned : List (String × Bool)) (missing : String × Bool) : Bool :=
  returned.all (fun row => decide (row = (body, true))) && decide (missing = ("ActionController::MissingFile", false))

theorem agrees_sound (body : String) (returned : List (String × Bool)) (missing : String × Bool)
    (h : agrees body returned missing = true) :
    (∀ row ∈ returned, row = (body, true)) ∧ missing = ("ActionController::MissingFile", false) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h

end Sigfactory.SentFiles
