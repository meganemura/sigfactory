import ResponseSelf

namespace Sigfactory.ResponseCertificate
open ResponseSelf

-- The frontend must overapproximate accesses, including those hidden
-- behind callbacks and binding observers. Unknown access may transfer.
inductive Access where
  | localEffect
  | capture
  | unknown
  deriving DecidableEq

inductive Statement where
  | scalar
  | arm (key : Nat) (effects : List Access)
  | other

def accepts : Statement → Bool
  | .scalar => true
  | .arm _ effects => effects.all (· == .localEffect)
  | .other => false

-- Overapproximate all possible transfers. An unselected arm may
-- contribute no effects. A failed registration may stop the trace.
inductive Runs : List Statement → List Event → Prop where
  | stop {ss} : Runs ss []
  | quiet {ss es} : Runs ss es → Runs (.scalar :: ss) (.quiet :: es)
  | register {k effects ss es} : Runs ss es →
      Runs (.arm k effects :: ss) (.register k :: es)
  | transfer {k effects ss es a} : a ∈ effects → a ≠ Access.localEffect →
      Runs (.arm k effects :: ss) es
  | arbitrary {ss es} : Runs (.other :: ss) es

theorem closed_trace {ss es} (trace : Runs ss es) (ok : ss.all accepts = true) :
    closed es = true := by
  induction trace with
  | stop => rfl
  | quiet _ ih | register _ ih =>
    have h := ih (Bool.and_eq_true_iff.mp (by simpa only [List.all_cons] using ok)).2
    simp [closed] at h ⊢
    exact h
  | transfer mem ne =>
    simp only [List.all_cons, Bool.and_eq_true, accepts] at ok
    exact False.elim (ne (eq_of_beq (List.all_eq_true.mp ok.1 _ mem)))
  | arbitrary => simp [accepts] at ok

theorem receiver {ss es} (trace : Runs ss es) (ok : ss.all accepts = true)
    (controller key r : Nat)
    (hit : r ∈ finish (es.foldl (step controller) ⟨[], []⟩) key) :
    r = controller := direct controller key es (closed_trace trace ok) r hit

example : [Statement.arm 1 [.localEffect], .other].all accepts = false := rfl
example : [Statement.arm 1 [.unknown]].all accepts = false := rfl
example : [Statement.arm 1 [.capture]].all accepts = false := rfl
example : [Statement.arm 1 [.localEffect], .scalar].all accepts = true := rfl

#print axioms receiver
end Sigfactory.ResponseCertificate
