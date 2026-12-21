namespace Sigfactory.MapResults

-- A finite trace of actual yields. The receiver may change during iteration.
inductive Exit where
  | emit (value : Nat)
  | stop (value : Nat)
  | raiseError (error : Nat)
  deriving DecidableEq

inductive Outcome where
  | array (values : List Nat)
  | scalar (value : Nat)
  | raised (error : Nat)
  deriving DecidableEq

def run : List Exit → Outcome
  | [] => .array []
  | .emit v :: rest =>
    match run rest with
    | .array vs => .array (v :: vs)
    | other => other
  | .stop v :: _ => .scalar v
  | .raiseError e :: _ => .raised e

def valid (A : Nat → Prop) : Outcome → Prop
  | .array vs => ∀ v ∈ vs, A v
  | .scalar _ => False
  | .raised _ => True

-- Ignore unreachable suffixes and emissions discarded on exception.
def safe (A : Nat → Prop) : List Exit → Prop
  | [] => True
  | .emit v :: rest => safe A rest ∧ (∀ vs, run rest = .array vs → A v)
  | .stop _ :: _ => False
  | .raiseError _ :: _ => True

theorem exactTrace (A xs) : valid A (run xs) ↔ safe A xs := by
  induction xs with
  | nil => simp [run, valid, safe]
  | cons e xs ih =>
    cases e with
    | emit v =>
      simp only [safe, ← ih, run]
      cases run xs <;> simp [valid, and_comm]
    | _ => simp [safe, run, valid]

theorem typed (A xs) (ok : ∀ e ∈ xs, match e with
    | .emit v => A v
    | .stop _ => False
    | .raiseError _ => True) : valid A (run xs) := by
  rw [exactTrace]
  induction xs with
  | nil => trivial
  | cons e xs ih =>
    have h := ok e (by simp)
    cases e with
    | emit v => exact ⟨ih (fun a m => ok a (by simp [m])), fun _ _ => h⟩
    | stop _ => exact False.elim h
    | raiseError _ => trivial

example : run [.emit 1, .stop 2] = .scalar 2 := rfl
#print axioms exactTrace
#print axioms typed
end Sigfactory.MapResults
