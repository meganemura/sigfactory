import LookupPair
import DecisionRevision

namespace Sigfactory.DecisionDispatch
open Lookup LookupPair PartialLookup DecisionRevision

def resolveAll : List Path → Option (List Nat)
  | [] => some []
  | p :: ps => do
    let i ← winner p
    let rest ← resolveAll ps
    pure (i :: rest)

inductive Resolved : List Path → List Nat → Prop where
  | nil : Resolved [] []
  | cons {p ps i ids} (hit : ∀ ys, Fits p ys → resolve ys = some i)
      (rest : Resolved ps ids) : Resolved (p :: ps) (i :: ids)

theorem winners (ps ids) (ok : resolveAll ps = some ids) :
    Resolved ps ids := by
  induction ps generalizing ids with
  | nil =>
    simp [resolveAll] at ok
    subst ids
    exact .nil
  | cons p ps ih =>
    cases hp : winner p <;> cases hs : resolveAll ps <;>
      simp [resolveAll, hp, hs] at ok
    subst ids
    exact .cons (fun _ fit => PartialLookup.sound fit hp) (ih _ hs)

def manifest (source claim : List Nat) (paths : List Path) (node : Nat) :=
  (resolveAll paths).map fun ids => (Context.mk source ids claim, node)

theorem derived (source claim paths node ctx n)
    (hit : manifest source claim paths node = some (ctx,n)) :
    Resolved paths ctx.dispatch := by
  cases h : resolveAll paths with
  | none => simp [manifest, h] at hit
  | some ids =>
    simp [manifest, h] at hit
    rw [← hit.1]
    exact winners _ _ h

theorem accepted (rs source claim) (paths : DecisionSlots.Origin → List Path) (node : DecisionSlots.Origin → Nat) (ts g)
    (ok : check rs (fun o => manifest source claim (paths o) (node o)) ts g = true)
    (r : DecisionSlots.Row) (seen : r ∈ rs) (b : Bool) (possible : b = true → r.mayNil = true) :
    let o := DecisionSlots.stamp r.slot r.site r.source b
    ∃ ctx n, (o,ctx,n) ∈ ts ∧ Resolved (paths o) ctx.dispatch ∧ RecordClosure.Proven g n := by
  obtain ⟨ctx,n,mem,hit,valid⟩ := current _ _ _ _ ok r seen b possible
  exact ⟨ctx,n,mem,derived _ _ _ _ _ _ hit,valid⟩

#print axioms accepted
end Sigfactory.DecisionDispatch
