import MixinAlias

namespace Sigfactory.MixinAst
open MixinAlias DispatchEffects

-- Straight-line, single lexical scope. Fresh object IDs supplied by
-- allocation sites must be distinct from all initial module tokens.
inductive Stmt where
  | allocate (slot id : String)
  | assign (dst src : String)
  | remove (slot : String)
  | define (slot methodName : String)

def lower (query : String) : List Stmt → List Event
  | [] => []
  | .allocate dst id :: tail => .bind dst (some id) :: lower query tail
  | .assign dst src :: tail => .copy dst src :: lower query tail
  | .remove dst :: tail => .bind dst none :: lower query tail
  | .define dst name :: tail =>
    if name = query then .write dst :: lower query tail else lower query tail

-- Reference semantics logs every successful definition at its owner.
abbrev Log := List (String × String)

def run (env : Env) : List Stmt → Option Log
  | [] => some []
  | .allocate dst id :: tail => run (set env dst (some id)) tail
  | .assign dst src :: tail => do
    let id ← env src
    run (set env dst (some id)) tail
  | .remove dst :: tail => do
    let _ ← env dst
    run (set env dst none) tail
  | .define dst name :: tail => do
    let id ← env dst
    let rest ← run env tail
    return (id,name) :: rest

def project (query : String) (log : Log) : List Row :=
  (log.filter fun w => w.2 == query).map fun w => ⟨w.1,true,[]⟩

theorem preserves (q env program log) (completed : run env program = some log) :
    writes env (lower q program) = some (project q log) := by
  induction program generalizing env log with
  | nil => simp [run] at completed; subst log; rfl
  | cons stmt rest ih =>
    cases stmt with
    | allocate dst id => exact ih _ _ completed
    | assign dst src =>
      cases h : env src <;> simp [run, h] at completed
      simp [lower, writes, h, ih _ _ completed]
    | remove dst =>
      cases h : env dst <;> simp [run, h] at completed
      exact ih _ _ completed
    | define dst name =>
      cases h : env dst <;> cases t : run env rest <;> simp [run, h, t] at completed
      subst log
      by_cases hit : name = q <;>
        simp [lower, writes, hit, h, ih _ _ t, project]

def accepts (q region env program) :=
  (run env program).isSome && clear region env (lower q program)

theorem sound (q region env program rows root)
    (ok : closed rows region = true) (inside : root ∈ region)
    (accepted : accepts q region env program = true) :
    ∃ log, run env program = some log ∧ ¬ Reaches (rows ++ project q log) root := by
  obtain ⟨done,away⟩ := Bool.and_eq_true_iff.mp accepted
  cases h : run env program with
  | none => simp [h] at done
  | some log =>
    obtain ⟨extra, eq, safe⟩ := MixinAlias.safe _ _ _ _ _ ok away inside
    rw [preserves q _ _ _ h] at eq
    exact ⟨log, rfl, by rw [Option.some.inj eq]; exact safe⟩

#print axioms preserves
#print axioms sound
end Sigfactory.MixinAst
