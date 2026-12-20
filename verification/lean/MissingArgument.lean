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

namespace Sigfactory.MissingArgument

-- The parser and dispatch witness identify the actual zero-argument body.
-- Lookup describes only the later bare identifier on this same receiver.
inductive Body where
  | literal
  | ivar (name : String)
  | raises
  | definesTarget

def invoke (l : Lookup) : Body → Option Lookup
  | .literal | .ivar _ => some l
  | .raises => none
  | .definesTarget => some { l with definedMethod := true }

def readonlyBody : Body → Bool
  | .literal | .ivar _ => true
  | _ => false

theorem reader_returns (b : Body) (safe : readonlyBody b = true) (l : Lookup) :
    invoke l b = some l := by
  cases b <;> simp_all [readonlyBody, invoke]

structure Action where
  body : Option Body
  localStep : Step

def execute (state : List String × Lookup) (a : Action) : Option (List String × Lookup) := do
  let l ← match a.body with
    | none => some state.2
    | some b => invoke state.2 b
  let env ← advance state.1 a.localStep
  return (env, l)

def safeAction (a : Action) := a.body.all readonlyBody

-- Erasing the calls to their local result steps preserves both termination
-- and the later lookup, for every initial environment and lookup.
theorem erase_readers (xs : List Action) (env : List String) (l : Lookup)
    (safe : xs.all safeAction = true) :
    xs.foldlM execute (env, l) =
      (((xs.map Action.localStep).foldlM advance env).map fun final => (final, l)) := by
  induction xs generalizing env with
  | nil => rfl
  | cons a xs ih =>
    simp only [List.all_cons, Bool.and_eq_true] at safe
    have one : execute (env, l) a = (advance env a.localStep).map (fun e => (e, l)) := by
      obtain ⟨b, s⟩ := a
      have ok := safe.1
      cases b with
      | none => cases h : advance env s <;> simp [execute, h]
      | some b =>
        have eq := reader_returns b (by simpa [safeAction] using ok) l
        cases h : advance env s <;> simp [execute, eq, h]
    cases h : advance env a.localStep with
    | none => simp [List.foldlM, one, h]
    | some e => simp [List.foldlM, one, h, ih e safe.2]

-- Feed the actual post-call lookup, including any changes, into the read.
def runReaders (xs : List Action) (arg outer : String) (l : Lookup)
    (rest : List String → String → Outcome) : Outcome :=
  match xs.foldlM execute ([], l) with
  | none => .earlierExit
  | some (env, after) =>
    match evaluate (!(env.contains arg)) arg outer after with
    | .dispatch name => rest env name
    | other => other

theorem readers_equivalent (xs : List Action) (arg outer : String) (l : Lookup)
    (safe : xs.all safeAction = true) (rest : List String → String → Outcome) :
    runReaders xs arg outer l rest = run (xs.map Action.localStep) arg outer l rest := by
  rw [runReaders, erase_readers xs [] l safe, run, sequence_spec]
  cases (xs.map Action.localStep).foldlM advance ([] : List String) <;> rfl

theorem readers_missing (xs : List Action) (arg outer : String) (l : Lookup)
    (env : List String) (safe : xs.all safeAction = true)
    (done : (xs.map Action.localStep).foldlM advance [] = some env)
    (bare : env.contains arg = false) (absent : l = ⟨false, false, false, false⟩) :
    xs.foldlM execute ([], l) = some (env, l) ∧
    ∀ rest, runReaders xs arg outer l rest = .missing arg := by
  refine ⟨by rw [erase_readers xs [] l safe, done]; rfl, ?_⟩
  intro rest
  rw [readers_equivalent xs arg outer l safe rest]
  exact sequence_missing _ _ _ _ env done bare absent rest

#guard (invoke ⟨false, false, false, false⟩ .raises).isNone
#guard (invoke ⟨false, false, false, false⟩ .definesTarget).any Lookup.definedMethod

end Sigfactory.MissingArgument
