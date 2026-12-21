import DefinitionEffects
import JointSupport

namespace Sigfactory.JointEffects
open JointSupport DefinitionEffects DispatchEffects

-- Assign each ID its proposition, including each trusted root.
def Valid (meaning : Nat → Prop) (rules : List Rule) :=
  ∀ r ∈ rules, (∀ x ∈ r.1, meaning x) → meaning r.2

theorem justified (meaning rules facts) (valid : Valid meaning rules)
    (ok : check rules facts = true) (x : Nat) (found : x ∈ facts) : meaning x := by
  have d := (exactSet rules facts ok x).mp found
  clear found
  induction d with
  | fire r m _ ih => exact valid r m ih

-- Separate proof obligations for every site. The rule set and meaning
-- must be bound to the same snapshot as the complete site inventory.
structure Site where
  direct : Nat
  indirect : Nat
  effects : List Effect
  rows : List Row
  hooks : List String

def obligations (sites : List Site) :=
  sites.flatMap fun s => [s.direct, s.indirect]

theorem protectedLookup (meaning rules facts) (sites : List Site) (region : List String) (name : String)
    (valid : Valid meaning rules) (ok : check rules facts = true)
    (bound : ∀ s ∈ sites, (meaning s.direct → DefinitionEffects.clear s.effects region name = true) ∧
      (meaning s.indirect → closed s.rows s.hooks = true))
    (all : (obligations sites).all (facts.contains ·) = true) :
    ∀ s ∈ sites, ¬ Threat s.effects region name s.rows s.hooks := by
  intro s mem
  have get : ∀ x ∈ [s.direct, s.indirect], meaning x := by
    intro x hx
    apply justified meaning rules facts valid ok
    exact List.contains_iff_mem.mp (List.all_eq_true.mp all x
      (List.mem_flatMap.mpr ⟨s, mem, hx⟩))
  exact excludesThreat _ _ _ _ _ (Bool.and_eq_true_iff.mpr
    ⟨(bound s mem).1 (get _ (by simp)), (bound s mem).2 (get _ (by simp))⟩)

-- Two sites. A hook shared by both must have its own evidence.
private def inventory : List Site :=
  [⟨1,3,[⟨none,some ["b"]⟩],[⟨"cb",false,[]⟩],["cb"]⟩, ⟨2,3,[⟨some ["Y"],none⟩],[⟨"cb",false,[]⟩],["cb"]⟩]

example : check [([],1),([],2),([],3)] [1,2,3] = true ∧
    (obligations inventory).all ([1,2,3].contains ·) = true ∧
    inventory.all (fun s => accept s.effects ["X"] "a" s.rows s.hooks) = true := by decide

example : (obligations inventory).all ([1,2].contains ·) = false := by decide
#print axioms protectedLookup
end Sigfactory.JointEffects
