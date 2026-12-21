import RecordClosure

namespace Sigfactory.DecisionReuse
open RecordClosure

-- Nodes identify complete claims, including slot, type and applicable premises.
def replay (g : List Rule) (cache : List Nat) :=
  g ++ cache.map (fun n => (n, []))

theorem conservative (g cache) :
    (∀ n, n ∈ solve (replay g cache) ↔ n ∈ solve g) ↔ cache ⊆ solve g := by
  constructor
  · intro same n old
    apply (same n).mp
    rw [least]
    exact Proven.intro (n, []) (by simp [replay, old]) (by simp)
  · intro current n
    constructor
    · apply transfer (replay g cache) (fun i => i ∈ solve g)
      intro r seen deps
      rcases List.mem_append.mp seen with localRule | seed
      · rw [least]
        exact Proven.intro r localRule (fun d hd => (least g d).mp (deps d hd))
      · obtain ⟨i, old, rfl⟩ := List.mem_map.mp seed
        exact current old
    · rw [least, least]
      exact monotone (by intro r hr; simp [replay, hr])

-- A smaller current witness graph suffices. Old evidence cannot seed it.
theorem witness (g w : List Rule) (cache : List Nat)
    (fresh : w ⊆ g) (covered : cache ⊆ solve w) :
    ∀ n, n ∈ solve (replay g cache) ↔ n ∈ solve g := by
  apply (conservative ..).mpr
  intro n hn
  exact (least g n).mpr (monotone fresh ((least w n).mp (covered hn)))

example : 1 ∉ solve [(1,[2]),(2,[1])] ∧
    1 ∈ solve (replay [(1,[2]),(2,[1])] [2]) := by decide

#print axioms conservative
#print axioms witness
end Sigfactory.DecisionReuse
