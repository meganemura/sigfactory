import DecisionSuper
import GuardedSuper

namespace Sigfactory.DecisionConditional
open SuperResult ExecutedSuper DecisionSuper PartialLookup ControllerRenders

-- Definition IDs share a body table across revisions. Changed definitions
-- get fresh IDs. Recompute the continuation for each input environment.
theorem replayTicket (source claim body old fresh a b node ctx x y t)
    (before : manifest source claim (calls body old) a node = some (ctx,node))
    (after : manifest source claim (calls body fresh) b node = some (ctx,node))
    (first : Fits a x) (second : Fits b y)
    (done : run body old x = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh y = some t := by
  rw [actual body old x _ (reached _ _ _ _ _ _ _ before x first)] at done
  rw [actual body fresh y _ (reached _ _ _ _ _ _ _ after y second)]
  exact replay body old fresh _ t done reads

def wrapper : Nat → Body
  | 0 => .fallback 0
  | n => .terminal n

theorem affected (env : Env) :
    run wrapper env [.body 0, .body 1] ≠ run wrapper env [.body 0, .body 2] ↔
      truthy (env 0) = false := by
  cases h : truthy (env 0) <;> simp [run, wrapper, h]

theorem visible {A : Type} [DecidableEq A] (observe : Value → A) (env : Env) :
    GuardedSuper.diff observe (run wrapper env [.body 0, .body 1])
      (run wrapper env [.body 0, .body 2]) =
      some (decide (truthy (env 0) = false ∧ observe (env 1) ≠ observe (env 2))) := by
  cases h : truthy (env 0) <;> simp [GuardedSuper.diff, run, wrapper, h]

#print axioms replayTicket
#print axioms affected
#print axioms visible
end Sigfactory.DecisionConditional
