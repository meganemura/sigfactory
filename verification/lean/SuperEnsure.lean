import SuperRescue
namespace Sigfactory.SuperEnsure
open ControllerRenders SuperEffects SuperRescue

-- The handler has already run. A failed cleanup escapes that handler.
def finish {A : Type} (s : State) (pending : Sum Bool A) (replacement : Value) :
    State × Sum Bool A :=
  if s.frozen then (s, .inl true)
  else ({s with first := replacement}, pending)

theorem visible {A : Type} (s : State) (p q : Sum Bool A) (x y : Value) :
    finish s p x ≠ finish s q y ↔ s.frozen = false ∧ (x ≠ y ∨ p ≠ q) := by
  cases h : s.frozen <;> by_cases e : x = y <;> simp [finish, h, e]

def run (handler : Bool → Bool) (out : State × Exit) (replacement : Value) :=
  finish out.1 (observe id handler out) replacement

theorem changed (handler : Bool → Bool) (s : State) (v arg x y z : Value) (lock : Bool) :
    let call := fun a => run handler (execute s v arg [.put a, if lock then .freeze else .fail]) z
    (call x).2 ≠ (call y).2 ↔
      truthy (s.field.getD .nil_) = false ∧ s.frozen = false ∧
      lock = false ∧ handler false = true ∧ x ≠ y := by
  cases h : truthy (s.field.getD .nil_) <;> cases m : s.frozen <;> cases lock <;>
    simp [run, finish, observe, execute, rhs, h, m] <;> split <;> simp_all

#print axioms visible
#print axioms changed
end Sigfactory.SuperEnsure
