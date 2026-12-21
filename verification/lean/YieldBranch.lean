import YieldOutput
namespace Sigfactory.YieldBranch
open YieldSource YieldOutput

-- Ordinary test outcomes can differ on each invocation. A separate
-- dominating outer block check is the only absence guard modeled here.
def sites (guarded present : Bool) (visits : List (Bool × Site Nat)) :=
  if guarded && !present then [] else (visits.filter Prod.fst).map Prod.snd

theorem checkedBranch (producer : List Nat) (c : Contract) (guarded present : Bool)
    (ok : check producer guarded (some c) = true)
    (allowed : c.required = true → present = true)
    (slot : Nat) (visits : List (Bool × Site Nat))
    (origin : ∀ v ∈ visits, v.2.incoming ∈ producer)
    (stable : ∀ v ∈ visits, v.1 = true → v.2.bindingAtYield slot = v.2.incoming) :
    safe present c (forward slot (sites guarded present visits)) := by
  apply checked producer guarded c ok present allowed
  · intro s mem
    unfold sites at mem
    split at mem
    · contradiction
    obtain ⟨v, h, rfl⟩ := List.mem_map.mp mem
    exact origin v (List.mem_filter.mp h).1
  · intro s mem
    unfold sites at mem
    split at mem
    · contradiction
    obtain ⟨v, h, rfl⟩ := List.mem_map.mp mem
    exact stable v (List.mem_filter.mp h).1 (List.mem_filter.mp h).2
  · intro g p
    simp [sites, g, p]

example : ¬ safe false ⟨false,[1]⟩
    (forward 0 (sites false false [(true, ⟨1, fun _ => 1⟩)])) := by
  exact optional_counterexample [1] 1 []

example : ¬ safe true ⟨true,[1]⟩
    (forward 0 (sites false true [(true, ⟨1, fun _ => 2⟩)])) := by
  simp [safe, forward, sites]
#print axioms checkedBranch
end Sigfactory.YieldBranch
