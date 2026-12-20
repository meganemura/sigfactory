namespace Sigfactory.MissingArgument

-- A bare identifier classified as a call by the Ruby parser. Receiver
-- and preceding arguments are evaluated before this read. Each flag
-- describes a lookup outcome before dispatch to the outer method.
structure Lookup where
  definedMethod : Bool
  generatedReader : Bool
  attributeMatch : Bool
  customFallback : Bool
  deriving DecidableEq

inductive Outcome where
  | earlierExit
  | missing (name : String)
  | dispatch (name : String)
  deriving DecidableEq

def evaluate (ready : Bool) (arg outer : String) (lookup : Lookup) : Outcome :=
  if !ready then .earlierExit
  else if lookup.definedMethod then .dispatch outer
  else if lookup.generatedReader then .dispatch outer
  else if lookup.attributeMatch then .dispatch outer
  else if lookup.customFallback then .dispatch outer
  else .missing arg

-- In this restricted fragment a successful lookup supplies a value.
-- The finding depends only on the unresolved branch.
theorem missing_iff (ready : Bool) (arg outer : String) (l : Lookup) :
    evaluate ready arg outer l = .missing arg ↔
      ready = true ∧ l.definedMethod = false ∧ l.generatedReader = false ∧
      l.attributeMatch = false ∧ l.customFallback = false := by
  cases l with
  | mk d g a f =>
    cases ready <;> cases d <;> cases g <;> cases a <;> cases f <;> simp [evaluate]

theorem before_dispatch (ready : Bool) (arg outer : String) (l : Lookup)
    (prefixDone : ready = true) (absent : l = ⟨false, false, false, false⟩) :
    evaluate ready arg outer l = .missing arg ∧
    ∀ name, evaluate ready arg outer l ≠ .dispatch name := by
  subst ready
  subst l
  exact ⟨rfl, fun _ h => by contradiction⟩

end Sigfactory.MissingArgument

namespace Sigfactory.MissingArgument

-- Only initialized names matter here. Values are never dispatched on.
inductive Step where
  | bind (dst : String)
  | copy (dst src : String)
  | read (src : String)
  | literal
  | unsupported

def advance (env : List String) : Step → Option (List String)
  | .bind dst => some (dst :: env)
  | .copy dst src => if src ∈ env then some (dst :: env) else none
  | .read src => if src ∈ env then some env else none
  | .literal => some env
  | .unsupported => none

-- A failed premise blocks certification, without predicting a Ruby exception.
def sequence (env : List String) (next : List String → Outcome) : List Step → Outcome
  | [] => next env
  | s :: ss => match advance env s with
    | none => .earlierExit
    | some env' => sequence env' next ss

theorem sequence_spec (steps : List Step) (env : List String) (next : List String → Outcome) :
    sequence env next steps =
      ((steps.foldlM advance env).map next).getD .earlierExit := by
  induction steps generalizing env with
  | nil => rfl
  | cons s ss ih =>
    cases h : advance env s with
    | none => simp [sequence, List.foldlM, h]
    | some env' => simp [sequence, List.foldlM, h, ih]

-- The continuation covers later arguments, dispatch and subsequent statements.
def run (steps : List Step) (arg outer : String) (l : Lookup)
    (rest : List String → String → Outcome) : Outcome :=
  sequence [] (fun env =>
    match evaluate (!(env.contains arg)) arg outer l with
    | .dispatch name => rest env name
    | other => other) steps

theorem sequence_missing (steps : List Step) (arg outer : String) (l : Lookup)
    (env : List String) (done : steps.foldlM advance [] = some env)
    (bare : env.contains arg = false) (absent : l = ⟨false, false, false, false⟩) :
    ∀ rest, run steps arg outer l rest = .missing arg := by
  intro rest
  rw [run, sequence_spec, done]
  have stop := (before_dispatch (!(env.contains arg)) arg outer l (by rw [bare]; rfl) absent).1
  simp only [Option.map_some, Option.getD_some, stop]

#guard ([Step.copy "y" "x", .bind "x"].foldlM advance []).isNone
#guard ([Step.bind "x", .copy "y" "x", .read "y"].foldlM advance []) == some ["y", "x"]
#guard ([Step.unsupported, .bind "x"].foldlM advance []).isNone

end Sigfactory.MissingArgument
