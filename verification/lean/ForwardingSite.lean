import MissingBinding

namespace Sigfactory.ForwardingSite
open NewBinding

-- At an inner public_send(selector, ...), the child's hidden packet
-- excludes the handler's first parameter. The selector is a separate
-- explicit argument, not another element removed from that packet.
structure Packet where
  args : List Nat
  keys : List String

inductive Delivery (p : Packet) : Nat → List String → Prop where
  | intact : Delivery p p.args.length p.keys
  | converted (m : Nat) (ks : List String) (tail : p.args.length = m+1)
      (noKeys : p.keys = []) : Delivery p m ks

-- With no keyword list, permit conversion of the last positional hash.
-- For explicit keywords this model requires the original split.
def keep (p : Packet) (s : Shape) (k : Keywords) : Bool :=
  if p.keys.isEmpty then MissingBinding.keep p.args.length .unknown s k
  else takes s k p.args.length p.keys

theorem exact (p : Packet) (s : Shape) (k : Keywords) :
    keep p s k = true ↔ ∃ n ks, Delivery p n ks ∧ Binds s k n ks := by
  constructor
  · intro h
    unfold keep at h
    split at h
    · rename_i none
      have empty : p.keys = [] := by simpa using none
      rw [MissingBinding.exact] at h
      cases size : p.args.length with
      | zero =>
        rw [size] at h
        exact ⟨_, _, .intact, by rw [size, empty]; exact h⟩
      | succ m =>
        rw [size] at h
        rcases h with hit | ⟨ks,hit⟩
        · exact ⟨_, _, .intact, by rw [size, empty]; exact hit⟩
        · exact ⟨_, _, .converted m ks size empty, hit⟩
    · exact ⟨_, _, .intact, (exact_shape _ _ _ _).mp h⟩
  · rintro ⟨n,ks,route,hit⟩
    cases route with
    | intact =>
      unfold keep
      split
      · rename_i none
        have empty : p.keys = [] := by simpa using none
        rw [MissingBinding.exact]
        rw [empty] at hit
        cases size : p.args.length <;> rw [size] at hit
        · exact hit
        · exact .inl hit
      · exact (exact_shape _ _ _ _).mpr hit
    | converted m keys size empty =>
      simpa [keep, empty, size] using MissingBinding.widen n s k ks hit

#print axioms exact
end Sigfactory.ForwardingSite
