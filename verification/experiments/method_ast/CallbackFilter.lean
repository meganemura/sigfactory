import CallbackRoot

namespace CallbackFilter
open CallbackRoot

inductive Filter where
  | all
  | only (actions : List Nat)
  | except (actions : List Nat)

def applies (action : Nat) : Filter → Bool
  | .all => true
  | .only xs => xs.contains action
  | .except xs => !(xs.contains action)

structure Hook where
  includeOn : Filter
  skipOn : Option Filter
  effect : Step

def active (a : Nat) (h : Hook) :=
  applies a h.includeOn && !(h.skipOn.any (applies a))

def plan (a : Nat) (hooks : List Hook) :=
  (hooks.filter (active a)).map Hook.effect

theorem inheritPlan (a : Nat) (base localHooks : List Hook) :
    plan a (base ++ localHooks) = plan a base ++ plan a localHooks := by
  simp [plan]

theorem single (a : Nat) (includeOn : Filter) (skipOn : Option Filter) :
    initialized (plan a [⟨includeOn, skipOn, .set⟩]) =
      (applies a includeOn && !(skipOn.any (applies a))) := by
  cases h : applies a includeOn <;> cases s : skipOn.any (applies a) <;>
    simp [plan, active, h, s, initialized, run, outcomes]

theorem exactAction (a : Nat) (hooks : List Hook) :
    initialized (plan a hooks) = true ↔
      Reaches (plan a hooks) false true ∧ ¬ Reaches (plan a hooks) false false :=
  criterion _

#print axioms inheritPlan
#print axioms single
#print axioms exactAction
end CallbackFilter
