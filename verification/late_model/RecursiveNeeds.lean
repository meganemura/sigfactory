-- From verification/lean run lean ../late_model/RecursiveNeeds.lean
-- A finite normal path in the single-parameter, single-send projection.
-- Forwarding must preserve the argument's identity. All possible normal
-- exits, including nonlocal exits, must be represented in the graph.
namespace RecursiveNeeds

inductive Step (α : Type) where
  | forward (next : α)
  | ask
  | skip
  deriving DecidableEq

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

namespace RecursiveNeeds

-- Concrete certificate. Missing nodes cannot silently become dead ends.
abbrev Graph := List (List (Step Nat))
def edge (g : Graph) (i : Nat) (s : Step Nat) : Prop :=
  s ∈ g[i]?.getD [.skip]

def allowed (region : List Nat) : Step Nat → Bool
  | .ask => true
  | .skip => false
  | .forward j => region.contains j

def check (g : Graph) (region : List Nat) (entry : Nat) : Bool :=
  region.contains entry && region.all fun i =>
    let steps := g[i]?.getD [.skip]
    !steps.isEmpty && steps.all (allowed region)

theorem checked {g region entry} (h : check g region entry = true) :
    ¬ Run (edge g) entry false := by
  apply (certificate (edge g) entry).mpr
  simp only [check, Bool.and_eq_true, List.contains_iff_mem, List.all_eq_true] at h
  refine ⟨fun k => k ∈ region, h.1, ?_, ?_⟩
  · intro i j hi e
    have pass := (h.2 i hi).2 (.forward j) e
    simpa [allowed] using pass
  · intro i hi e
    have pass := (h.2 i hi).2 .skip e
    contradiction

def cycle : Graph := [[.forward 1], [.ask, .forward 0]]
example : check cycle [0,1] 0 = true := by decide
example : check cycle [0] 0 = false := by decide
example : check [[.forward 1], [.ask, .forward 0, .skip]] [0,1] 0 = false := by decide
example : check [[.forward 1]] [0,1] 0 = false := by decide
example : check [[]] [0] 0 = false := by decide

end RecursiveNeeds

namespace RecursiveNeeds

def witness (g : Graph) (i : Nat) : List Nat → Bool
  | [] => decide (Step.ask ∈ g[i]?.getD [.skip])
  | j :: rest => decide (Step.forward j ∈ g[i]?.getD [.skip]) && witness g j rest

theorem witnessed {g i path} (h : witness g i path = true) : Run (edge g) i true := by
  induction path generalizing i with
  | nil =>
    simp only [witness, decide_eq_true_eq] at h
    exact .ask h
  | cons j rest ih =>
    simp only [witness, Bool.and_eq_true, decide_eq_true_eq] at h
    exact .forward h.1 (ih h.2)

def accept (g : Graph) (region : List Nat) (entry : Nat) (path : List Nat) :=
  check g region entry && witness g entry path

theorem accepted {g r i p} (h : accept g r i p = true) :
    Run (edge g) i true ∧ ¬ Run (edge g) i false := by
  rw [accept, Bool.and_eq_true] at h
  exact ⟨witnessed h.2, checked h.1⟩

example : accept cycle [0,1] 0 [1] = true := by decide
example : accept cycle [0,1] 0 [1,0,1] = true := by decide
example : accept cycle [0,1] 0 [0,1] = false := by decide
example : accept [[.forward 0]] [0] 0 [0,0] = false := by decide
example : accept [[.ask, .skip]] [0] 0 [] = false := by decide

end RecursiveNeeds
