import RaiseGuard
namespace Sigfactory.RaiseBoundary
open ControllerRenders

-- Each attempted send returns nonlocally or enters a matched rescue.
-- The Bool encodes the guard result, not an index test.
inductive Exit where
  | returned (v : Value)
  | raised
  | exhausted
  deriving DecidableEq

def loop : List (Sum Bool Value) → Exit
  | [] => .exhausted
  | .inr v :: _ => .returned v
  | .inl true :: _ => .raised
  | .inl false :: xs => loop xs

theorem origin (xs : List (Sum Bool Value)) (v : Value)
    (h : loop xs = .returned v) : Sum.inr v ∈ xs := by
  induction xs with
  | nil => simp [loop] at h
  | cons x xs ih =>
    rcases x with b | w
    · cases b
      · exact List.mem_cons_of_mem _ (ih h)
      · simp [loop] at h
    · simp [loop] at h
      simp [h]

theorem last (xs : List (Sum Bool Value)) (x : Sum Bool Value)
    (h : x ≠ .inl false) : loop (xs ++ [x]) ≠ .exhausted := by
  induction xs with
  | nil =>
    rcases x with b | v
    · cases b <;> simp_all [loop]
    · simp [loop]
  | cons y ys ih =>
    rcases y with b | w
    · cases b <;> simp [loop, ih]
    · simp [loop]

theorem direct (out : Unit × Sum Nat Value) (v : Value)
    (h : (RaiseGuard.run 0 1 none true out .false_).2 = .inr v) :
    v = .false_ := ((RaiseGuard.returns ..).mp h).1.symm

#print axioms origin
#print axioms last
#print axioms direct
end Sigfactory.RaiseBoundary
