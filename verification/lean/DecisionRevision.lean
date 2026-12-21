import DecisionSlots

namespace Sigfactory.DecisionRevision
open DecisionSlots DecisionInventory RecordClosure

-- Tokens denote exact supplied bytes or independently resolved identities.
structure Context where
  source : List Nat
  dispatch : List Nat
  claim : List Nat
  deriving DecidableEq

abbrev Ticket := Origin × Context × Nat

-- The current manifest binds both the claim context and the proof node.
def check (rs : List Row) (now : Origin → Option (Context × Nat)) (ts : List Ticket)
    (g : List Rule) :=
  let known := solve g
  (ts.all fun t => decide (now t.1 = some t.2) && known.contains t.2.2) &&
    DecisionSlots.audit rs (ts.map Prod.fst)
      (fun p => (ts.filter (fun t => t.1.2.1 == p)).map fun t => t.2.2) g

theorem current (rs now ts g) (ok : check rs now ts g = true)
    (r : Row) (seen : r ∈ rs) (b : Bool) (possible : b = true → r.mayNil = true) :
    ∃ ctx n, (stamp r.slot r.site r.source b, ctx, n) ∈ ts ∧
      now (stamp r.slot r.site r.source b) = some (ctx,n) ∧ Proven g n := by
  unfold check at ok
  obtain ⟨all, aligned⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨listed, _⟩ := originRequired rs _ _ g aligned r seen b possible
  obtain ⟨⟨origin,ctx,n⟩, mem, eq⟩ := List.mem_map.mp listed
  change origin = _ at eq
  subst origin
  have valid := List.all_eq_true.mp all _ mem
  simp only [Bool.and_eq_true, decide_eq_true_eq, List.contains_iff_mem, least] at valid
  exact ⟨ctx,n,mem,valid⟩

#print axioms current
end Sigfactory.DecisionRevision
