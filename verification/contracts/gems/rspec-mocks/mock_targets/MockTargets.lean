/- Ruby binds one positional argument before entering a syntax method.
   Only receive forwards the block to the constructed object. -/
namespace Sigfactory.MockTargets

inductive Builder where
  | single | every | matcher
  deriving DecidableEq

inductive Built (α : Type) where
  | one (object : α)
  | all (klass : α)
  | message (name : α) (block : Option α)

def build (builder : Builder) (args : List α) (block : Option α) : Option (Built α) :=
  match args with
  | [arg] => some (match builder with
    | .single => .one arg
    | .every => .all arg
    | .matcher => .message arg block)
  | _ => none

def kind : Built α → Builder
  | .one _ => .single
  | .all _ => .every
  | .message _ _ => .matcher

def input : Built α → α
  | .one obj | .all obj | .message obj _ => obj

theorem result (b : Builder) (args : List α) (block : Option α) (out : Built α)
    (h : build b args block = some out) :
    args = [input out] ∧ kind out = b := by
  match args with
  | [] | _ :: _ :: _ => simp [build] at h
  | [arg] => cases b <;> simp [build] at h <;> subst out <;> simp [kind, input]

def name : Builder → String
  | .single => "RSpec::Mocks::AllowanceTarget"
  | .every => "RSpec::Mocks::AnyInstanceAllowanceTarget"
  | .matcher => "RSpec::Mocks::Matchers::Receive"

def rows (b : Builder) : List String :=
  [none, some 1].flatMap fun block =>
    [[], [2], [2, 3]].map fun args =>
      match build b args block with
      | some out => name (kind out)
      | none => "ArgumentError"

def agrees (observed : List String) : Bool :=
  observed == [Builder.single, .every, .matcher].flatMap rows

def expected (b : Builder) : List String :=
  ["ArgumentError", name b, "ArgumentError", "ArgumentError", name b, "ArgumentError"]

theorem agrees_sound (observed : List String) (h : agrees observed = true) :
    observed = expected .single ++ expected .every ++ expected .matcher := by
  simp [agrees] at h
  subst observed
  decide

end Sigfactory.MockTargets
