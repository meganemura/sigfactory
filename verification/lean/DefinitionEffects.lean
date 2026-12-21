import MixinFootprint
namespace Sigfactory.DefinitionEffects
open SelectorBound DispatchEffects

-- Each execution context contributes a separate rectangle of final
-- effects. Owner IDs include the instance/singleton distinction.
structure Effect where
  owners : Bound
  names : Bound

def hits (e : Effect) (owner name : String) :=
  allows e.owners owner && allows e.names name

def clear (effects : List Effect) (region : List String) (name : String) :=
  effects.all fun e => region.all fun owner => !hits e owner name

theorem exactClear (effects region name) :
    clear effects region name = true ↔
    ∀ e ∈ effects, ∀ owner ∈ region,
      allows e.owners owner = false ∨ allows e.names name = false := by
  simp [clear, hits, List.all_eq_true]

-- Rows describe implicit effects of hooks for this query. Missing
-- summaries fail closed, even when the direct effects are disjoint.
def accept (effects : List Effect) (region : List String) (name : String)
    (rows : List Row) (hooks : List String) :=
  clear effects region name && closed rows hooks

inductive Threat (effects : List Effect) (region : List String) (name : String)
    (rows : List Row) (hooks : List String) : Prop
  | direct (e) (mem : e ∈ effects) (o) (inside : o ∈ region) (hit : hits e o name = true)
  | indirect (h) (root : h ∈ hooks) (reach : Reaches rows h)

theorem excludesThreat (effects region name rows hooks)
    (ok : accept effects region name rows hooks = true) :
    ¬ Threat effects region name rows hooks := by
  obtain ⟨direct, indirect⟩ := Bool.and_eq_true_iff.mp ok
  intro danger
  cases danger with
  | direct e mem o inside hit =>
    have no := List.all_eq_true.mp (List.all_eq_true.mp direct e mem) o inside
    simp [hit] at no
  | indirect h root reach => exact excludes _ _ indirect h reach root

example : clear [⟨none,some ["b"]⟩,⟨some ["Y"],none⟩] ["X"] "a" = true := by decide
example : clear [⟨none,none⟩] ["X"] "a" = false := by decide
example : accept [] ["X"] "a" [] ["callback"] = false := by decide
#print axioms exactClear
#print axioms excludesThreat
end Sigfactory.DefinitionEffects
