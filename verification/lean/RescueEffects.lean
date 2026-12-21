import RescueOrder
namespace Sigfactory.RescueEffects

-- none continues selection. Left is a matcher error, right a handler token.
abbrev Result := Option (Sum Nat Nat)
variable {S : Type}
abbrev Matcher (S : Type) := S → S × Result

def run : List (Matcher S) → Matcher S
  | [], s => (s, none)
  | m :: ms, s =>
    let (t, r) := m s
    match r with
    | none => run ms t
    | some x => (t, some x)

theorem append (xs ys : List (Matcher S)) (s : S) :
    run (xs ++ ys) s =
      match run xs s with
      | (t, none) => run ys t
      | (t, some x) => (t, some x) := by
  induction xs generalizing s with
  | nil => rfl
  | cons m ms ih =>
    rcases h : m s with ⟨t, _ | x⟩ <;> simp [run, h, ih]

-- Characterize safe substitution under arbitrary earlier and later clauses.
theorem contextual (a b : Matcher S) :
    (∀ s, run [a,b] s = run [b,a] s) ↔
    ∀ pre post s, run (pre ++ ([a,b] ++ post)) s = run (pre ++ ([b,a] ++ post)) s := by
  constructor
  · intro h pre post s
    rw [append, append]
    cases run pre s with
    | mk t r =>
      cases r with
      | none => simp only [append, h]
      | some => rfl
  · intro h s
    exact h [] [] s

def liftClause (k : Nat) (c : RescueOrder.Clause) : Matcher S :=
  fun s => (s, if c.accepts k then some (.inr c.output) else none)

theorem pureSelection (k : Nat) (cs : List RescueOrder.Clause) (s : S) :
    run (cs.map (liftClause k)) s = (s, (RescueOrder.first k cs).map Sum.inr) := by
  induction cs with
  | nil => rfl
  | cons c cs ih => cases h : c.accepts k <;> simp [run, liftClause, RescueOrder.first, h, ih]

#print axioms contextual
#print axioms pureSelection
end Sigfactory.RescueEffects
