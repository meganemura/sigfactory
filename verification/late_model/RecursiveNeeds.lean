-- From verification/lean run lean ../late_model/RecursiveNeeds.lean
-- A finite normal path in the single-parameter, single-send projection.
-- Forwarding must preserve the argument's identity. All possible normal
-- exits, including nonlocal exits, must be represented in the graph.
namespace RecursiveNeeds

inductive Step (α : Type) where
  | forward (next : α)
  | ask
  | skip

inductive Run {α : Type} (edges : α → Step α → Prop) : α → Bool → Prop where
  | ask {i} : edges i .ask → Run edges i true
  | skip {i} : edges i .skip → Run edges i false
  | forward {i j seen} : edges i (.forward j) → Run edges j seen → Run edges i seen

-- Local obligations suffice even with cycles. The induction is on the
-- finite execution, not on a hypothetical acyclic call graph.
theorem mandatory {α : Type} {edges : α → Step α → Prop} (inside : α → Prop)
    (closed : ∀ i j, inside i → edges i (.forward j) → inside j)
    (noSkip : ∀ i, inside i → ¬ edges i .skip)
    {i seen} (run : Run edges i seen) (start : inside i) : seen = true := by
  induction run with
  | ask => rfl
  | skip h => exact (noSkip _ start h).elim
  | forward h _ ih => exact ih (closed _ _ start h)

-- needs_depth.rb base_only. Index zero is the branch at the tail.
-- A positive index counts forwarding calls left before that branch.
-- Forgetting the counter permits more paths than the concrete fixture.
inductive Relay (depth : Nat) (bypass : Bool) : Nat → Step Nat → Prop where
  | down (k : Nat) : Relay depth bypass (k+1) (.forward k)
  | again : Relay depth bypass 0 (.forward depth)
  | base : Relay depth bypass 0 .ask
  | escape : bypass = true → Relay depth bypass 0 .skip

theorem relayMandatory {depth i seen} (run : Run (Relay depth false) i seen) :
    seen = true := by
  apply mandatory (fun _ => True) (by intros; trivial) _ run trivial
  intro k _ h
  cases h with
  | escape e => contradiction

theorem reaches {depth b seen} (tail : Run (Relay depth b) 0 seen) (i : Nat) :
    Run (Relay depth b) i seen := by
  induction i with
  | zero => exact tail
  | succ k ih => exact .forward (.down k) ih

-- Non-vacuity and a negative control with the same recursive edge.
theorem normal (depth : Nat) : Run (Relay depth false) depth true :=
  reaches (.forward .again (reaches (.ask .base) depth)) depth

theorem bypassed (depth : Nat) : Run (Relay depth true) depth false :=
  reaches (.forward .again (reaches (.skip (.escape rfl)) depth)) depth

-- Conversely every node without a finite skipping path belongs to some
-- closed region. This is a characterization, not an extraction algorithm.
theorem certificate {α : Type} (edges : α → Step α → Prop) (i : α) :
    (¬ Run edges i false) ↔
    ∃ inside : α → Prop, inside i ∧
      (∀ a b, inside a → edges a (.forward b) → inside b) ∧
      (∀ a, inside a → ¬ edges a .skip) := by
  constructor
  · intro safe
    refine ⟨fun k => ¬ Run edges k false, safe, ?_, ?_⟩
    · exact fun _ _ h e r => h (.forward e r)
    · exact fun _ h e => h (.skip e)
  · rintro ⟨inside, start, closed, noSkip⟩ run
    cases mandatory inside closed noSkip run start

end RecursiveNeeds
