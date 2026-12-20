import CaseReturns

namespace Sigfactory.StringReturns
open CaseReturns

inductive Part where
  | literal (s : String)
  | splice (index : Nat)

inductive Context where
  | bare | ivar | writer

-- Each splice is a distinct evaluation, even for repeated expressions.
-- none represents failure to obtain a normally converted string.
def render (convert : Nat → Option String) : List Part → Option String
  | [] => some ""
  | part :: rest => do
    let head ← match part with
      | .literal s => some s
      | .splice i => convert i
    let tail ← render convert rest
    return head ++ tail

-- Only plain assignment is modelled. A successful setter's own result
-- need not be text. Safe navigation would add a nil path and is excluded.
def evaluate (context : Context) (parts : List Part)
    (convert : Nat → Option String) (setter : String → Option Value) : Option Value := do
  let rhs ← render convert parts
  match context with
  | .writer =>
    let _ ← setter rhs
    return .text rhs
  | _ => return .text rhs

theorem normal (context : Context) (parts : List Part) (convert : Nat → Option String)
    (setter : String → Option Value) (v : Value)
    (h : evaluate context parts convert setter = some v) :
    ∃ s, render convert parts = some s ∧ v = .text s := by
  cases eq : render convert parts with
  | none => simp [evaluate, eq] at h
  | some s =>
    refine ⟨s, rfl, ?_⟩
    cases context with
    | writer => cases hs : setter s <;> simp [evaluate, eq, hs] at h <;> exact h.symm
    | _ => simp [evaluate, eq] at h; exact h.symm

structure Evidence where
  key : String
  context : Context
  parts : List Part
  rounds : List (String × String)
  saved : String × String
  definitions : List (String × List String)

def Verified (e : Evidence) : Prop :=
  e.rounds = [result e.key, result e.key] ∧ e.saved = result e.key ∧
  e.definitions = [output e.key] ∧
  ∀ convert setter v, evaluate e.context e.parts convert setter = some v → IsText v

theorem verified (e : Evidence)
    (stable : e.rounds = [result e.key, result e.key])
    (saved : e.saved = result e.key)
    (emitted : e.definitions = [output e.key]) : Verified e := by
  refine ⟨stable, saved, emitted, ?_⟩
  intro convert setter v h
  obtain ⟨s, _, eq⟩ := normal _ _ _ _ _ h
  exact ⟨s, eq⟩

#guard evaluate .writer [.literal "html"] (fun _ => none) (fun _ => some .nil) == some (.text "html")
#guard evaluate .writer [.literal "html"] (fun _ => none) (fun _ => none) == none
#guard evaluate .bare [.splice 0] (fun _ => none) (fun _ => none) == none

end Sigfactory.StringReturns
