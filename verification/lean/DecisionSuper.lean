import DecisionDispatch
import PartialSuper

namespace Sigfactory.DecisionSuper
open DecisionRevision SuperLookup PartialLookup PartialSuper
open LookupPair (Path)

-- One selector dependency, with its reached continuation in order.
def manifest (source claim : List Nat) (calls : Nat → Bool) (xs : Path) (node : Nat) :=
  (path calls (pessimistic xs)).map fun ids => (Context.mk source ids claim, node)

theorem reached (source claim calls xs node ctx n)
    (hit : manifest source claim calls xs node = some (ctx,n)) :
    ∀ ys, Fits xs ys → path calls ys = some ctx.dispatch := by
  cases h : path calls (pessimistic xs) with
  | none => simp [manifest, h] at hit
  | some ids =>
    simp [manifest, h] at hit
    rw [← hit.1]
    exact (pathExact calls xs ids).mp h

theorem accepted (rs source claim calls) (paths : DecisionSlots.Origin → Path)
    (node : DecisionSlots.Origin → Nat) (ts g)
    (ok : DecisionRevision.check rs (fun o => manifest source claim calls (paths o) (node o)) ts g = true)
    (r : DecisionSlots.Row) (seen : r ∈ rs) (b : Bool) (possible : b = true → r.mayNil = true) :
    let o := DecisionSlots.stamp r.slot r.site r.source b
    ∃ ctx n, (o,ctx,n) ∈ ts ∧ RecordClosure.Proven g n ∧
      ∀ ys, Fits (paths o) ys → path calls ys = some ctx.dispatch := by
  obtain ⟨ctx,n,mem,hit,valid⟩ := current _ _ _ _ ok r seen b possible
  exact ⟨ctx,n,mem,valid,reached _ _ _ _ _ _ _ hit⟩

#print axioms accepted
end Sigfactory.DecisionSuper
