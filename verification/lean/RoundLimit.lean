/- Workspace checks a candidate before Results.grown? can buy another
round. This file separates that scheduling decision from acceptance.

* rounds += 1 indexes comparisons by n. last starts at ROUNDS (12).
* settled? compares methods, variables and parameters as sets. A fixed
  point also needs unchanged raising names, local notes and no again.
* grew? is strict inclusion of with_types. The count is of distinct rows.
* grown? checks no losses, with one exception for method results from
  Array[untyped] to a named element. With a fill it also needs a new typed
  key. Otherwise it requires a new arm. Either route expires at LONGEST.
* circles can only stop ordinary growth earlier. taking_turns, stuck,
  never_typed and new tuple or record questions consume fresh keys.
* Guard questions have five tries. Changed blocks and body reads can
  bypass ends. The bound below starts after the final such retry, including
  withdrawals of yielded, bodied and guarded evidence.
* unsettled keeps typed rows present unchanged in both passes. This is
  weaker than checking again against only those surviving assumptions.
-/
namespace Sigfactory.RoundLimit

-- The finite project bounds the number of distinct typed rows per pass.
-- Their types may come from an infinite set.
def Continue (last n before after : Nat) (grown : Prop) : Prop :=
  n < last ∨ before < after ∨ (n < 60 ∧ grown)

theorem stops (last start capacity : Nat) (count : Nat → Nat) (grown : Nat → Prop)
    (bound : ∀ n, count n ≤ capacity) :
    ∃ n, start ≤ n ∧ n ≤ max start (max last 60) + capacity ∧
      ¬ Continue last n (count n) (count (n+1)) (grown n) := by
  let base := max start (max last 60)
  apply Classical.byContradiction
  intro never
  have rise (i : Nat) (hi : i ≤ capacity + 1) : i ≤ count (base + i) := by
    induction i with
    | zero => exact Nat.zero_le _
    | succ i ih =>
      have step : Continue last (base+i) (count (base+i)) (count (base+i+1)) (grown (base+i)) :=
        Classical.byContradiction fun h => never ⟨base+i, by unfold base; omega,
          by unfold base; omega, h⟩
      have old := ih (by omega)
      unfold Continue at step
      have limits : last ≤ base ∧ 60 ≤ base := by unfold base; omega
      change i + 1 ≤ count (base + i + 1)
      omega
  have h := rise (capacity+1) (Nat.le_refl _)
  have := bound (base + (capacity+1))
  omega

-- A row includes the full decision, not just a method name. Each checked
-- row has a local justification from the premises it read.
variable {Row : Type}

def Sound (valid : Row → Prop) (rows : List Row) := ∀ r ∈ rows, valid r

theorem oneMore {valid : Row → Prop} {before after : List Row}
    (reads : Row → Row → Prop)
    (check : ∀ r ∈ after, (∀ x ∈ before, reads r x → valid x) → valid r)
    (old : Sound valid before) : Sound valid after :=
  fun r mem => check r mem (fun x m _ => old x m)

-- It suffices to justify the old inputs actually used by retained rows.
-- This permits unrelated unsound candidates to be dropped.
theorem retained {valid : Row → Prop} {before after : List Row}
    (reads : Row → Row → Prop)
    (check : ∀ r ∈ after, (∀ x ∈ before, reads r x → valid x) → valid r)
    (inputs : ∀ r ∈ before, r ∈ after → ∀ x ∈ before, reads r x → valid x) :
    ∀ r ∈ before, r ∈ after → valid r :=
  fun r prev now => check r now (inputs r prev now)

theorem settled (step : List Row → List Row)
    (same : ∀ a b, (∀ r, r ∈ a ↔ r ∈ b) → ∀ r, r ∈ step a ↔ r ∈ step b)
    (before : List Row) (fixed : ∀ r, r ∈ before ↔ r ∈ step before) :
    ∀ r, r ∈ step before ↔ r ∈ step (step before) :=
  same _ _ fixed

-- Two identical observations can depend on a disappearing input. At the
-- next pass the dependent row disappears too. Equality alone is no proof.
def recheck (input : Bool × Bool) : Bool × Bool := (false, input.1)

theorem lag :
    let original := (true, true)
    let next := recheck original
    original.2 = next.2 ∧ next.2 ≠ (recheck next).2 := by decide

-- An unconstrained block callback can alternate, bypassing ends each time.
theorem retryForever (block : Bool) : (!block) ≠ block ∧ (!(!block)) = block := by
  cases block <;> decide

#print axioms stops
#print axioms oneMore
#print axioms retained
#print axioms settled
#print axioms lag
#print axioms retryForever
end Sigfactory.RoundLimit
