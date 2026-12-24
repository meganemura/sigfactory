/- A model as a Hash, for every application.

   Ruby runs the first def of `serializable_hash` that the model's ancestors
   hold. Active Model's makes a Hash, and each one before it that the
   contract read hands on what `super` gives. So a chain of such defs gives
   a Hash or raises (`a_chain_gives_a_hash`), and `as_json` makes a Hash
   from it, under a root or not (`as_json_gives_a_hash`). A def of anybody
   else may give another value (`a_strange_def_breaks_it`), which is why the
   type falls when one is there. -/
namespace Sigfactory.SerializedHashes

inductive Value where
  | hash | other | raised
  deriving DecidableEq

inductive Body where
  /-- The value is a Hash that the body makes. -/
  | makes
  /-- The value is what `super` gives. -/
  | handsOn
  | raises
  /-- A def of the app or of a gem that no one read. -/
  | strange
  deriving DecidableEq

/-- What the first def gives, with the ones behind it. A `super` with no def
    behind it raises NoMethodError. -/
def run : List Body → Value
  | [] => .raised
  | .makes :: _ => .hash
  | .raises :: _ => .raised
  | .strange :: _ => .other
  | .handsOn :: rest => run rest

/-- `as_json` of a model: Hash's own `as_json` makes a new Hash, and a root
    puts it in one more. What it gives for another value is not known. -/
def asJson (_root : Bool) (chain : List Body) : Value := run chain

theorem a_chain_gives_a_hash (chain : List Body) (known : ∀ body ∈ chain, body ≠ .strange) : run chain ≠ .other := by
  induction chain with
  | nil => simp [run]
  | cons first rest ih =>
    cases first with
    | handsOn => exact ih (fun body member => known body (by simp [member]))
    | strange => exact absurd rfl (known .strange (by simp))
    | makes => simp [run]
    | raises => simp [run]

theorem as_json_gives_a_hash (root : Bool) (chain : List Body) (known : ∀ body ∈ chain, body ≠ .strange) : asJson root chain ≠ .other :=
  a_chain_gives_a_hash chain known

theorem a_strange_def_breaks_it (rest : List Body) : run (.handsOn :: .strange :: rest) = .other := rfl

/-- The checker `certify` asks. -/
def agrees (classes : List String) : Bool := !classes.isEmpty && classes.all (· == "Hash")

theorem agrees_sound (classes : List String) (h : agrees classes = true) : ∀ name ∈ classes, name = "Hash" := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

end Sigfactory.SerializedHashes
