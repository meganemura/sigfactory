-- Frame for the assignment itself. The RHS may change dispatch.
import CoreRuby
import FormatOutput
namespace Sigfactory.FormatPrefix
open CoreRuby FormatSelection

def Frame (s t : State) : Prop :=
  HeapClassStable s t ∧ s.methods = t.methods ∧
  s.singletonMethods = t.singletonMethods ∧ s.ancestors = t.ancestors ∧
  s.consts = t.consts

theorem store (s : State) (oid : ObjId) (x : IvarName) (v : Val) :
    Frame s (s.writeIvar oid x v) :=
  ⟨heapClassStable_writeIvar _ _ _ _, rfl, rfl, rfl, rfl⟩

theorem prefix_frame {lib p oid x rhs s t v}
    (assignment : Eval lib p oid (.ivarWrite x rhs) s t (.val v))
    (rhsSafe : ∀ u, Eval lib p oid rhs s u (.val v) → Frame s u) :
    Frame s t := by
  cases assignment with
  | ivarWrite h =>
    obtain ⟨heap, methods, singles, ancestors, consts⟩ := rhsSafe _ h
    exact ⟨heapClassStable_trans heap (heapClassStable_writeIvar _ _ _ _),
      methods, singles, ancestors, consts⟩

-- The suffix contract must hold for every framed state. In particular
-- it cannot assume an unchanged request, response or controller ivar.
theorem normal {lib p oid x rhs s t v} (arms : List Arm) (tags : List Nat)
    (result : State → Nat → Prop)
    (assignment : Eval lib p oid (.ivarWrite x rhs) s t (.val v))
    (rhsSafe : ∀ u, Eval lib p oid rhs s u (.val v) → Frame s u)
    (suffix : ∀ u, Frame s u → ∀ tag, result u tag → ∃ key, select arms key = some tag)
    (accepted : FormatOutput.accepts arms tags = true) :
    ∀ tag, result t tag → tag ∈ tags := by
  intro tag h
  obtain ⟨key, selected⟩ := suffix t (prefix_frame assignment rhsSafe) tag h
  exact FormatOutput.normal arms tags key tag accepted selected

#print axioms prefix_frame
#print axioms normal
end Sigfactory.FormatPrefix
