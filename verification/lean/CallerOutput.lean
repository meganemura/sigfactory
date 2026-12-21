import CallerUnion
namespace Sigfactory.CallerOutput
open CallerUnion

structure Param where
  optional : Bool
  tags : List Nat

def check (optional : Bool) (calls : List Input) (written : Option Param) : Bool :=
  match written with
  | none => false
  | some p => p.optional == optional && exactUnion p.tags calls

-- Outer none means no argument. Ruby nil is an ordinary tag.
def allows (p : Param) : Option Nat → Bool
  | none => p.optional
  | some t => p.tags.contains t

theorem exactInputs (optional : Bool) (calls : List Input) (p : Param)
    (ok : check optional calls (some p) = true) :
    allows p none = optional ∧
    ∀ t, allows p (some t) = true ↔ ∃ c ∈ calls, t ∈ alternatives c := by
  obtain ⟨shape, valid⟩ := Bool.and_eq_true_iff.mp ok
  refine ⟨beq_iff_eq.mp shape, ?_⟩
  intro t
  simp only [allows, List.contains_iff_mem]
  constructor
  · exact justified _ _ valid t
  · rintro ⟨c, member, ht⟩
    obtain ⟨tags, eq, _, sub⟩ := covers _ _ valid c member
    subst c
    exact sub t ht

#print axioms exactInputs
end Sigfactory.CallerOutput
