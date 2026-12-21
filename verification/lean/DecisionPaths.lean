import DecisionReuse
namespace Sigfactory.DecisionPaths
open RecordClosure DecisionReuse

-- Outer IDs distinguish all required site/alternative/slot combinations.
-- Inner IDs are interchangeable sufficient proofs for that one obligation.
def check (paths : List Nat) (proofs : Nat → List Nat) (known : List Nat) :=
  !paths.isEmpty && paths.all fun p => (proofs p).any known.contains

theorem exact (paths proofs g) :
    check paths proofs (solve g) = true ↔
      paths ≠ [] ∧ ∀ p ∈ paths, ∃ n ∈ proofs p, Proven g n := by
  cases paths <;> simp [check, List.all_eq_true, List.any_eq_true, least]

theorem restore (paths proofs g w cache)
    (fresh : w ⊆ g) (covered : cache ⊆ solve w) :
    check paths proofs (solve (replay g cache)) = true ↔
      check paths proofs (solve g) = true := by
  simp only [check, Bool.and_eq_true, List.all_eq_true, List.any_eq_true,
    List.contains_iff_mem, witness g w cache fresh covered]

theorem sound {A : Type} (paths proofs g) (ok : check paths proofs (solve g) = true)
    (claim : Nat → Prop)
    (step : ∀ r ∈ g, (∀ d ∈ r.2, claim d) → claim r.1)
    (path : A → Nat) (allowed : A → Prop)
    (complete : ∀ a, path a ∈ paths)
    (bind : ∀ a n, n ∈ proofs (path a) → claim n → allowed a) :
    ∀ a, allowed a := by
  intro a
  obtain ⟨n, member, valid⟩ := (exact ..).mp ok |>.2 _ (complete a)
  exact bind a n member (transfer g claim step n ((least ..).mpr valid))

-- Reusing the same facts after adding an uncovered alternative fails.
example : check [0] (fun p => [p]) [0] = true ∧
    check [0,1] (fun p => [p]) [0] = false := by decide

#print axioms restore
#print axioms sound
end Sigfactory.DecisionPaths
