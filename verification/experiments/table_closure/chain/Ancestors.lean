import Reach

namespace Chain.Ancestors
open Reach

variable {Slot Index : Type} {g : Rules Slot} {seed : Slot → Prop}

inductive Path (edge : Slot → Slot → Prop) : Slot → Slot → Prop where
  | here (x) : Path edge x x
  | next {x y z} : edge x y → Path edge y z → Path edge x z

theorem witness (edge : Slot → Slot → Prop)
    (covers : ∀ x y, g.input x y → ¬ Base g y → edge x y)
    {x} (route : Route g seed x) :
    ¬ Base g x ∧ ∃ y, seed y ∧ Path edge x y := by
  induction route with
  | start h fresh => exact ⟨fresh, _, h, .here _⟩
  | step _ input fresh ih =>
    obtain ⟨prior, y, hy, path⟩ := ih
    exact ⟨fresh, y, hy, .next (covers _ _ input prior) path⟩

-- Every followed target in a packing must consume a distinct decision.
theorem packing (edge : Slot → Slot → Prop)
    (covers : ∀ x y, g.input x y → ¬ Base g y → edge x y)
    (target : Index → Slot)
    (apart : ∀ i j y, Path edge (target i) y → y ≠ target i →
      Path edge (target j) y → y ≠ target j → i = j)
    (follows : ∀ i, Known g seed (target i) ∧ ¬ Base g (target i) ∧ ¬ seed (target i)) :
    ∃ charge : Index → Subtype seed, Function.Injective charge := by
  classical
  have one (i : Index) : ∃ y : Subtype seed, Path edge (target i) y.val := by
    obtain ⟨known, fresh, _⟩ := follows i
    obtain ⟨y, hy, path⟩ := (witness edge covers (upper known fresh)).2
    exact ⟨⟨y, hy⟩, path⟩
  let charge := fun i => Classical.choose (one i)
  have path (i) : Path edge (target i) (charge i).val := Classical.choose_spec (one i)
  have different (i) : (charge i).val ≠ target i :=
    fun eq => (follows i).2.2 (eq ▸ (charge i).property)
  refine ⟨charge, ?_⟩
  intro i j eq
  apply apart i j (charge i).val (path i) (different i)
  · rw [eq]; exact path j
  · rw [eq]; exact different j

#print axioms witness
#print axioms packing
end Chain.Ancestors
