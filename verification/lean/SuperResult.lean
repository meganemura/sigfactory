import SuperInventory
import ControllerRenders

namespace Sigfactory.SuperResult
open Lookup SuperLookup Sigfactory.ControllerRenders

-- Zero-argument pure expressions. A read can be an ivar or a
-- separately justified observation such as an ancestor count.
inductive Body where
  | terminal (key : Nat)
  | delegate
  | fallback (key : Nat)

abbrev Env := Nat → Value
abbrev Trace := Value × List Nat

def run (body : Nat → Body) (env : Env) : List Slot → Option Trace
  | [] | .blocked :: _ => none
  | .miss :: rest => run body env rest
  | .body id :: rest =>
    match body id with
    | .terminal k => some (env k, [k])
    | .delegate => run body env rest
    | .fallback k =>
      if truthy (env k) then some (env k, [k])
      else (run body env rest).map fun t => (t.1, k :: t.2)

def continues (body : Nat → Body) (id : Nat) :=
  match body id with
  | .terminal _ => false
  | _ => true

-- Conservative path: include even a possibly skipped super target.
def eval (body : Nat → Body) (env : Env) : List Nat → Option Trace
  | [] => none
  | id :: ids =>
    match body id with
    | .terminal k => some (env k, [k])
    | .delegate => eval body env ids
    | .fallback k =>
      if truthy (env k) then some (env k, [k])
      else (eval body env ids).map fun t => (t.1, k :: t.2)

theorem project (body env slots ids)
    (p : path (continues body) slots = some ids) :
    run body env slots = eval body env ids := by
  induction slots using run.induct body env generalizing ids <;>
    simp [run, path, continues, *, Option.map] at p ⊢
  all_goals try split at p <;> simp at p
  all_goals subst ids; simp [eval, Option.map, *]

theorem replay (body old fresh ids t)
    (done : eval body old ids = some t)
    (matchReads : ∀ k ∈ t.2, old k = fresh k) :
    eval body fresh ids = some t := by
  induction ids using eval.induct body old generalizing t <;>
    simp [eval, *, Option.map] at done ⊢
  all_goals try split at done <;> simp at done
  all_goals first | solve_by_elim | subst t; rw [← matchReads _ List.mem_cons_self]
  all_goals first | rw [ite_eq_left (by assumption)] | rw [ite_eq_right (by assumption)]
  -- Only a failed fallback reads the tail.
  rename_i ih _ u e
  have tail := ih u e (fun j m => matchReads j (List.mem_cons_of_mem _ m))
  rw [tail]

theorem preserve (body old fresh before after t)
    (same : SuperInventory.agree (continues body) before after = true)
    (done : run body old before = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh after = some t := by
  obtain ⟨ids,a,b⟩ := (SuperInventory.exact _ _ _).mp same
  rw [project _ _ _ _ a] at done
  rw [project _ _ _ _ b]
  exact replay _ _ _ _ _ done reads

#print axioms preserve
end Sigfactory.SuperResult
