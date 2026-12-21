namespace Sigfactory.Outbox

-- One key, sequential attempts. A completed mark requires acceptance.
inductive Step where
  | before | afterAccept | marked
  deriving DecidableEq

structure State where
  stored : Bool
  pending : Bool
  accepted : Nat
  deriving DecidableEq

def dispatch (s : State) (event : Step) : State :=
  if s.pending then
    match event with
    | .before => s
    | .afterAccept => { s with accepted := s.accepted + 1 }
    | .marked => { s with pending := false, accepted := s.accepted + 1 }
  else s

def run (commit : Bool) (events : List Step) :=
  events.foldl dispatch ⟨commit, commit, 0⟩

theorem rollback (events) : run false events = ⟨false,false,0⟩ := by
  unfold run
  induction events with
  | nil => rfl
  | cons e es ih => exact ih

theorem stop (s : State) (done : s.pending = false) (events : List Step) :
    events.foldl dispatch s = s := by
  induction events with
  | nil => rfl
  | cons e es ih => simp [dispatch, done, ih]

-- Count deliveries before the first mark separately from the mark itself.
theorem account (events : List Step) (n : Nat) :
    events.foldl dispatch ⟨true,true,n⟩ =
      ⟨true, !(events.contains .marked),
        n + (events.takeWhile (· != .marked)).count .afterAccept +
          (if events.contains .marked then 1 else 0)⟩ := by
  induction events generalizing n with
  | nil => simp
  | cons e es ih =>
    cases e <;> simp [dispatch, stop, ih,
      Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

theorem recoverable (events) :
    (run true events).pending = true ∨ 0 < (run true events).accepted := by
  unfold run
  rw [account]
  cases h : List.contains events Step.marked <;> simp

#guard decide (run true [.afterAccept, .marked] = ⟨true,false,2⟩)
#print axioms rollback
#print axioms account
#print axioms recoverable

-- After a crash the dispatcher sees only its local durable fields.
-- The same future script cannot yield one acceptance in both worlds.
def localView (s : State) := (s.stored, s.pending)

theorem ambiguous (plan : Bool × Bool → List Step) :
    ∃ a b : State, a = run true [.before] ∧ b = run true [.afterAccept] ∧
      localView a = localView b ∧
      ¬ (((plan (localView a)).foldl dispatch a).accepted = 1 ∧
         ((plan (localView b)).foldl dispatch b).accepted = 1) := by
  refine ⟨_, _, rfl, rfl, rfl, ?_⟩
  let events := plan (true, true)
  change ¬ ((events.foldl dispatch ⟨true,true,0⟩).accepted = 1 ∧
    (events.foldl dispatch ⟨true,true,1⟩).accepted = 1)
  rw [account, account]
  dsimp
  omega

#print axioms ambiguous
end Sigfactory.Outbox
