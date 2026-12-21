import TailCallee
namespace Sigfactory.TransactionResult
open TailCallee TailFrame

-- Zero denotes Ruby nil. Only model exceptions reaching the adapter
-- rescue boundary. Keep the state at that boundary, including commits.
def rescueRollback {S : Type} (rollback : Nat → Bool) (r : Result S) : Result S :=
  (r.1, match r.2 with
    | .inl e => if rollback e then .inr 0 else .inl e
    | .inr v => .inr v)

def normal {S : Type} (r : Result S) (A : Nat → Prop) :=
  ∀ v, r.2 = .inr v → A v

theorem nullable {S : Type} (r : Result S) (rollback) (A : Nat → Prop)
    (blockResult : normal r A) :
    normal (rescueRollback rollback r) (fun v => A v ∨ v = 0) := by
  rcases r with ⟨s, e | v⟩
  · cases h : rollback e <;> simp [normal, rescueRollback, h]
  · exact fun x hx => Or.inl (blockResult x hx)

theorem rewritten {S : Type} (prepare : Frame → Result S) (body : Frame → Block S)
    (adapter : Nat → S → Block S → Result S) (f : Frame) (key : Nat)
    (pr br : List Nat) (fresh : key ∉ pr ++ br)
    (hp : supported pr prepare)
    (hb : ∀ a s, supported br (fun g => body g a s))
    (rollback : Nat → Bool) (A : Nat → Prop)
    (typed : ∀ arg initial, normal (body f arg initial) A)
    (forward : ∀ receiver s, prepare f = (s, .inr receiver) →
      ∀ v, (adapter receiver s (body f)).2 = .inr v →
        ∃ arg initial, (body f arg initial).2 = .inr v) :
    normal (wrapped (program prepare body
      (fun r s b => rescueRollback rollback (adapter r s b))) f key)
      (fun v => A v ∨ v = 0) := by
  rw [TailCallee.rewrite _ _ _ _ _ _ _ fresh hp hb]
  unfold program
  cases h : prepare f with
  | mk s out =>
    cases out with
    | inl => simp [normal]
    | inr v =>
      apply nullable
      intro x hx
      obtain ⟨arg, initial, returned⟩ := forward v s h x hx
      exact typed arg initial x returned

example : rescueRollback (fun _ => true) (true, .inl 1) = (true, .inr 0) := rfl
example : rescueRollback (fun _ => true) (false, .inl 1) = (false, .inr 0) := rfl
#print axioms rewritten
end Sigfactory.TransactionResult
