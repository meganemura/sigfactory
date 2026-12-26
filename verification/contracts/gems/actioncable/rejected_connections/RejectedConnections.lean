/- A refused connection, for every application.

   The method runs the logger and then `raise`. A list of statements that
   holds one that raises never returns, whatever the ones before it do
   (`a_raise_never_returns`), so the type of the call is `bot`. -/
namespace Sigfactory.RejectedConnections

inductive End where
  | returned | raised
  deriving DecidableEq

/-- Statements one after another: the first that raises ends the method. -/
def run : List End → End
  | [] => .returned
  | .raised :: _ => .raised
  | .returned :: rest => run rest

theorem a_raise_never_returns (before after : List End) : run (before ++ .raised :: after) = .raised := by
  induction before with
  | nil => rfl
  | cons first rest ih => cases first <;> simp [run, ih]

def agrees (ends : List End) : Bool := !ends.isEmpty && ends.all (· = .raised)

theorem agrees_sound (ends : List End) (h : agrees ends = true) : ∀ result ∈ ends, result = .raised := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.RejectedConnections
