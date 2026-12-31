import ExpressionRules

namespace Sigfactory.CoreRuby.Chain

/-- Separate from the type of the entire field. Every observed read
must still hold a value produced by a covered write to this field. -/
def readKey (owner item : String) : String :=
  "H_read_from_write:" ++ owner ++ ":" ++ item

def deriveRead (gamma : List String) (reach sub : Reach) (p : Program)
    (owner item : String) : Option Rbs :=
  if gamma.contains (readKey owner item) then
    match inferIvarType gamma (chooseValue valueRules) reach sub p owner item with
    | none => none
    | some _ =>
      match mapOption (chooseValue valueRules) (p.writesReachable reach owner item) with
      | some (t :: ts) => some (ofUnion (t :: ts))
      | _ => none
  else none

/-- The witness identifies a reaching write and the value still stored.
It supplies no type and cannot use an uninitialized read as a write. -/
def WriteOrigin (lib : LibStep) (p : Program) (reach : Reach) (owner item : String)
    (self : ObjId) (entry : State) : Prop :=
  ∃ rhs before after v o, rhs ∈ p.writesReachable reach owner item ∧
    Eval lib p self (.ivarWrite item rhs) before after (.val v) ∧
    entry.heap self = some o ∧ o.ivars item = v

theorem deriveRead_sound {lib gamma reach sub p owner item r self entry final v}
    (derived : deriveRead gamma reach sub p owner item = some r)
    (origin : WriteOrigin lib p reach owner item self entry)
    (read : Eval lib p self (.ivarRead item) entry final (.val v)) (anc) :
    readKey owner item ∈ gamma ∧ r.holds anc v := by
  obtain ⟨rhs, before, after, value, o, mem, wrote, heap, kept⟩ := origin
  unfold deriveRead at derived
  split at derived
  next enabled =>
    refine ⟨by simpa using enabled, ?_⟩
    split at derived
    · contradiction
    split at derived
    next t ts mapped =>
      cases derived
      obtain ⟨ty, inList, answer⟩ := mapOption_mem mapped rhs mem
      cases read with
      | ivarRead row =>
        rw [heap] at row
        cases row
        rw [kept]
        cases wrote with
        | ivarWrite evaluated =>
          exact ofUnion_holds anc ⟨ty, inList, allValuesSound answer evaluated⟩
    · contradiction
  · contradiction

#print axioms deriveRead_sound

/-- The plan decoder supplies the two reach tables, the program and query.
Keep the initial nil in an instance variable's type, even before its first write. -/
def dispatch (rule : String) (gamma : List String) (reach sub : Reach)
    (p : Program) (owner item : String) : Option String :=
  match rule with
  | "read" => emit (deriveRead gamma reach sub p owner item)
  | "ivar" => emit (deriveIvar gamma (chooseValue valueRules) reach sub p owner item)
  | "result" => emit (deriveResult gamma (chooseValue valueRules) reach sub p owner item)
  | _ => none

end Sigfactory.CoreRuby.Chain

namespace Sigfactory.CoreRuby.Chain

/-- Facts reported after dispatch are consequences of the generated
answer, even when the existing spelling differs. -/
theorem ivarEvidence {gamma reach sub p owner item text}
    (ok : dispatch "ivar" gamma reach sub p owner item = some text) :
    p.reachClosed reach sub owner = true ∧
    ∃ ts, mapOption (exprTyWithGiven (chooseValue valueRules))
      (p.writesReachable reach owner item) = some ts ∧
      emit (some (ofUnion (.nil :: ts))) = some text := by
  obtain ⟨r, hr, _⟩ := emit_spec (show emit (deriveIvar gamma (chooseValue valueRules)
    reach sub p owner item) = some text from ok)
  unfold deriveIvar inferIvarType at hr
  split at hr
  · contradiction
  next guards =>
    have rejected := guards
    simp at guards
    split at hr
    next ts writes =>
      refine ⟨guards.2, ts, writes, ?_⟩
      change emit (deriveIvar gamma (chooseValue valueRules) reach sub p owner item) = _ at ok
      rw [deriveIvar, inferIvarType, ite_eq_right rejected, writes] at ok
      exact ok
    · contradiction

theorem resultEvidence {gamma reach sub p owner item text}
    (ok : dispatch "result" gamma reach sub p owner item = some text) :
    p.reachClosed reach sub owner = true ∧ p.aliasesOutside reach owner = true ∧
      ∃ body, p.reachableDefs reach owner item = [(owner, body)] := by
  obtain ⟨r, hr, _⟩ := emit_spec (show emit (deriveResult gamma (chooseValue valueRules)
    reach sub p owner item) = some text from ok)
  unfold deriveResult inferResultType at hr
  rw [inferResultTypeFuel] at hr
  split at hr
  · contradiction
  next guards =>
    simp at guards
    refine ⟨guards.2, guards.1.1.2, ?_⟩
    split at hr
    · contradiction
    next body found =>
      unfold Program.uniqueMethodBody at found
      split at found
      next c value defs =>
        split at found
        next eq =>
          simp at eq
          subst c
          exact ⟨value, defs⟩
        · contradiction
      · contradiction

#print axioms ivarEvidence
#print axioms resultEvidence
end Sigfactory.CoreRuby.Chain

namespace Sigfactory.CoreRuby.Chain

/-- One failed program guard suffices for all queries in this plan. -/
theorem dispatch_havoc {p : Program} (blocked : p.hasHavoc = true)
    (rule gamma reach sub owner item) :
    dispatch rule gamma reach sub p owner item = none := by
  unfold dispatch
  split <;> simp [deriveIvar, deriveResult, deriveRead, inferIvarType,
    inferResultType, inferResultTypeFuel, blocked, emit]

#print axioms dispatch_havoc

/-- A successful read query spells a type of the observed value, conditional
on the named origin premise. This says nothing about uninitialized reads. -/
theorem dispatchRead_sound {lib gamma reach sub p owner item text self entry final v}
    (answer : dispatch "read" gamma reach sub p owner item = some text)
    (origin : WriteOrigin lib p reach owner item self entry)
    (read : Eval lib p self (.ivarRead item) entry final (.val v)) (anc) :
    readKey owner item ∈ gamma ∧ ∃ r, Spells r text ∧ r.holds anc v := by
  obtain ⟨r, derived, spells⟩ := emit_spec
    (show emit (deriveRead gamma reach sub p owner item) = some text from answer)
  obtain ⟨named, holds⟩ := deriveRead_sound derived origin read anc
  exact ⟨named, r, spells, holds⟩

#print axioms dispatchRead_sound
end Sigfactory.CoreRuby.Chain
