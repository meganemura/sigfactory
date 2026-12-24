/- A record that is read again, for every application.

   Ruby runs the first def of `reload` that the record's ancestors hold.
   Each one of the library either gives the record (`Persistence`), hands on
   what the next one gives (`super`, `super.tap`), or raises. So a chain of
   such defs gives the record or raises, however many there are
   (`a_chain_gives_the_record`). A def of anybody else in between may give
   another value (`a_strange_def_breaks_it`), which is why the type falls
   when one is there. -/
namespace Sigfactory.RecordReloads

inductive End where
  | self | other | raised
  deriving DecidableEq

inductive Body where
  /-- The last statement is `self`. -/
  | gives
  /-- The value is what `super` gives. -/
  | handsOn
  | raises
  /-- A def of the app or of a gem that no one read. -/
  | strange
  deriving DecidableEq

/-- What the first def gives, with the ones behind it. A `super` with no def
    behind it raises NoMethodError. -/
def run : List Body → End
  | [] => .raised
  | .gives :: _ => .self
  | .raises :: _ => .raised
  | .strange :: _ => .other
  | .handsOn :: rest => run rest

theorem a_chain_gives_the_record (chain : List Body) (known : ∀ body ∈ chain, body ≠ .strange) : run chain ≠ .other := by
  induction chain with
  | nil => simp [run]
  | cons first rest ih =>
    cases first with
    | handsOn => exact ih (fun body member => known body (by simp [member]))
    | strange => exact absurd rfl (known .strange (by simp))
    | gives => simp [run]
    | raises => simp [run]

theorem a_strange_def_breaks_it (rest : List Body) : run (.handsOn :: .strange :: rest) = .other := rfl

def agrees (ends : List End) : Bool := !ends.isEmpty && ends.all (· ≠ .other)

theorem agrees_sound (ends : List End) (h : agrees ends = true) : ∀ result ∈ ends, result ≠ .other := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.RecordReloads
