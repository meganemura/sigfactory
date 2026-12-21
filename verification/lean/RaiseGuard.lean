import BareRaise
namespace Sigfactory.RaiseGuard
open ControllerRenders

variable {S E : Type}

-- Direct "raise if test" or "raise unless test", followed by a literal
-- (implicit nil for a terminal conditional). Include predicate effects.
def decision (unlessMode : Bool) (out : S × Sum E Value) : S × Sum E Bool :=
  (out.1, out.2.map id (fun v => truthy v != unlessMode))

def run (fallback caught : E) (outer : Option E) (unlessMode : Bool)
    (out : S × Sum E Value) (literal : Value) :=
  BareRaise.handle fallback caught outer (decision unlessMode out) literal

theorem returns (f e : E) (a : Option E) (u : Bool) (out : S × Sum E Value)
    (lit v : Value) :
    (run f e a u out lit).2 = .inr v ↔
      lit = v ∧ ∃ x, out.2 = .inr x ∧ truthy x = u := by
  rcases out with ⟨s, err | x⟩
  · simp [run, BareRaise.handle, decision]
  · cases h : truthy x <;> cases u <;> simp [run, BareRaise.handle, decision, h]

theorem removal (f e : E) (a : Option E) (u : Bool) (s : S)
    (out : S × Sum E Value) (lit : Value) :
    run f e a u out lit = (s, .inl e) ↔
      out.1 = s ∧ (out.2 = .inl e ∨ ∃ x, out.2 = .inr x ∧ truthy x ≠ u) := by
  unfold run
  rw [BareRaise.transparent]
  rcases out with ⟨t, err | x⟩
  · simp [decision]
  · cases h : truthy x <;> cases u <;> simp [decision, h]

#print axioms returns
#print axioms removal
end Sigfactory.RaiseGuard
