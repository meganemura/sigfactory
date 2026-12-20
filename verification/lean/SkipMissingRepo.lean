import ChangeCallers

namespace Sigfactory.SkipMissingRepo

-- Two independent memo slots. Some coordinates can come from the argument
-- and others from the associated Repo. None on both fields means absent.
structure Input where
  localOwner : Bool
  localName : Bool
  owner : Bool
  name : Bool
  warm : Bool
  comments : Bool

inductive Mode where
  | update | comments | valid | offline | assign | reject
  deriving DecidableEq

abbrev Events := List String

def path (i : Input) (comments : Bool) :=
  ChangeCallers.path comments (if i.owner then "explicit" else "local")
    (if i.name then "override" else "project")

def warm (i : Input) (comments : Bool) := if comments then i.comments else i.warm

-- Original evaluation order. Without a Repo the owner fallback can fail
-- before the name. A present but incomplete Repo can instead reach join.
def original (i : Input) (comments : Bool) : Except String String :=
  if warm i comments then .ok (ChangeCallers.path comments "cached" "old")
  else if !i.localOwner && !i.localName && !i.owner then .error "missing_user_name"
  else if !i.localOwner && !i.localName && !i.name then .error "missing_name"
  else if !(i.owner || i.localOwner) || !(i.name || i.localName) then .error "join_error"
  else .ok (path i comments)

def resolved (i : Input) := (i.owner || i.localOwner) && (i.name || i.localName)

def repaired (i : Input) (comments : Bool) : Option String :=
  if warm i comments then some (ChangeCallers.path comments "cached" "old")
  else if resolved i then some (path i comments) else none

theorem endpoint (i : Input) (comments : Bool) :
    repaired i comments = (original i comments).toOption := by
  unfold repaired original resolved
  split
  · rfl
  · cases i.localOwner <;> cases i.localName <;>
      cases i.owner <;> cases i.name <;> simp [Except.toOption]

def ready (i : Input) := (i.warm && i.comments) || resolved i

theorem preflight (i : Input) :
    ready i = ((repaired i false).isSome && (repaired i true).isSome) := by
  unfold ready repaired warm
  cases i.warm <;> cases i.comments <;> cases resolved i <;> rfl

def start : Mode → Events
  | .assign | .reject => ["select"]
  | _ => []

def success : Mode → Events
  | .assign => ["queued", "done"]
  | .reject => ["delivered", "select", "done"]
  | _ => ["true"]

def deferred : Mode → Events
  | .assign | .reject => ["select", "done"]
  | _ => ["skip"]

-- Events count calls at the transport and persistence boundaries.
def old (m : Mode) (u c : Except String String) : Events :=
  match m with
  | .offline => ["true"]
  | .update => match u with
    | .ok p => [p, "write", "true"]
    | .error e => [e]
  | .comments => match c with
    | .ok q => [q, "sorted"]
    | .error e => [e]
  | _ => start m ++ (match u with
    | .error e => [e]
    | .ok p => [p, "write"] ++ (match c with
      | .error e => [e]
      | .ok q => [q] ++ success m))

def fixed (m : Mode) (u c : Option String) (both : Bool) : Events :=
  match m with
  | .offline => ["true"]
  | .update => match u with
    | some p => [p, "write", "true"]
    | none => ["skip"]
  | .comments => match c with
    | some q => [q, "sorted"]
    | none => ["skip"]
  | _ => if both then start m ++ [u.getD "", "write", c.getD ""] ++ success m
         else deferred m

def accepted (m : Mode) (u c : Except String String) : Bool :=
  match m with
  | .offline => true
  | .update => u.isOk
  | .comments => c.isOk
  | _ => u.isOk && c.isOk

def run (after : Bool) (m : Mode) (i : Input) :=
  if after then fixed m (repaired i false) (repaired i true) (ready i)
  else old m (original i false) (original i true)

-- Relate the two independent implementations for arbitrary endpoint paths.
theorem repair (m : Mode) (i : Input) :
    run true m i = if accepted m (original i false) (original i true)
      then run false m i else deferred m := by
  simp only [run, preflight, endpoint]
  cases original i false <;> cases original i true <;> cases m <;> rfl

theorem preserve_success (m : Mode) (i : Input)
    (ok : accepted m (original i false) (original i true) = true) :
    run true m i = run false m i := by rw [repair, ok]; rfl

theorem no_request_or_write (m : Mode) (i : Input)
    (failed : accepted m (original i false) (original i true) = false) :
    run true m i = ["skip"] ∨ run true m i = ["select", "done"] := by
  rw [repair, failed]
  cases m <;> simp [deferred]

end Sigfactory.SkipMissingRepo
