import SafeNavigationChange

namespace Sigfactory.ChangeCallers
open SafeNavigationChange

-- The two flags for overrides describe four test setups. Both false means
-- no argument. Otherwise a separate Repo supplies strings or nil.
structure Inputs where
  warm : Bool
  attached : Bool
  owner : Bool
  name : Bool

structure Trace where
  calls : List String
  result : String
  cached : Bool
  deriving DecidableEq

def path (comments : Bool) (owner name : String) :=
  "repos/" ++ owner ++ "/" ++ name ++ "/issues/7" ++ if comments then "/comments" else ""

-- Project the expression from Change 1 into the caller's event trace.
abbrev Obs := Observation (List String) String String

def fallback (safe attached : Bool) (calls : List String) : Obs :=
  let read : Obs := ⟨calls ++ ["repo_name", "repo"],
    .returned (if attached then some "Repo" else none)⟩
  finish safe read fun s receiver =>
    match receiver with
    | none => ⟨s, .raised "name@60"⟩
    | some _ => ⟨s, .returned (some "project")⟩

def build (comments : Bool) (owner : String) (argument : Obs) : Trace :=
  match argument.result with
  | .raised e => ⟨argument.state, e, false⟩
  | .returned value =>
    let calls := argument.state ++ ["number", "init", "join"]
    match value with
    | none => ⟨calls, "TypeError@join", false⟩
    | some name => ⟨calls, path comments owner name, true⟩

def run (comments safe : Bool) (i : Inputs) : Trace :=
  if i.warm then ⟨[], path comments "cached" "old", true⟩
  else
    let supplied := i.owner || i.name
    let first := if supplied then ["user_name"] else []
    let ownerCalls := if i.owner then first else first ++ ["owner_name", "repo"]
    if !i.owner && !i.attached then ⟨ownerCalls, "user_name@64", false⟩
    else
      let calls := ownerCalls ++ if supplied then ["name"] else []
      let argument := if i.name then ⟨calls, .returned (some "override")⟩
                      else fallback safe i.attached calls
      build comments (if i.owner then "explicit" else "local") argument

-- These are exhaustive over the modeled paired setups, not arbitrary Repos.
theorem reaches_iff (comments safe : Bool) (i : Inputs) :
    "repo_name" ∈ (run comments safe i).calls ↔
      i.warm = false ∧ (i.owner = true ∨ i.attached = true) ∧ i.name = false := by
  obtain ⟨w,a,o,n⟩ := i
  cases comments <;> cases safe <;> cases w <;> cases a <;> cases o <;> cases n <;> decide

theorem changed_iff (comments : Bool) (i : Inputs) :
    run comments false i ≠ run comments true i ↔
      i.warm = false ∧ i.attached = false ∧ i.owner = true ∧ i.name = false := by
  obtain ⟨w,a,o,n⟩ := i
  cases comments <;> cases w <;> cases a <;> cases o <;> cases n <;> decide

theorem cache_success_preserved (comments : Bool) (i : Inputs) :
    (run comments false i).cached = (run comments true i).cached := by
  obtain ⟨w,a,o,n⟩ := i
  cases comments <;> cases w <;> cases a <;> cases o <;> cases n <;> decide

theorem first_failure (comments safe : Bool) :
    run comments safe ⟨false, false, false, false⟩ =
      ⟨["owner_name", "repo"], "user_name@64", false⟩ := by
  rfl

theorem failure_moves (comments : Bool) :
    run comments false ⟨false, false, true, false⟩ =
      ⟨["user_name", "name", "repo_name", "repo"], "name@60", false⟩ ∧
    run comments true ⟨false, false, true, false⟩ =
      ⟨["user_name", "name", "repo_name", "repo", "number", "init", "join"], "TypeError@join", false⟩ :=
  ⟨rfl, rfl⟩

end Sigfactory.ChangeCallers
