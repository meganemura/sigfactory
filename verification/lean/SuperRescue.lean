import SuperEffects
namespace Sigfactory.SuperRescue
open ControllerRenders SuperEffects

-- Left is an uncaught exception (true for FrozenError).
-- A normal parent returns the final packet element.
def observe {A : Type} (view : Value → A) (catchError : Bool → Bool)
    (out : State × Exit) : Sum Bool A :=
  match out.2 with
  | .sent xs => .inr (view (xs.getLast?.getD .nil_))
  | .raised => if catchError false then .inr (view out.1.first) else .inl false
  | .frozen => if catchError true then .inr (view out.1.first) else .inl true

def caller {A : Type} (view : Value → A) (catchError : Bool → Bool)
    (s : State) (v arg x : Value) (freeze : Bool) :=
  observe view catchError (execute s v arg [.put x, if freeze then .freeze else .fail])

theorem changed {A : Type} (view : Value → A) (catchError : Bool → Bool)
    (s : State) (v arg x y : Value) (freeze : Bool) :
    caller view catchError s v arg x freeze ≠ caller view catchError s v arg y freeze ↔
      truthy (s.field.getD .nil_) = false ∧ s.frozen = false ∧
      catchError freeze = true ∧ view x ≠ view y := by
  cases h : truthy (s.field.getD .nil_) <;> cases m : s.frozen <;> cases freeze <;>
    simp [caller, observe, execute, rhs, h, m] <;> split <;> simp_all

#print axioms changed
end Sigfactory.SuperRescue
