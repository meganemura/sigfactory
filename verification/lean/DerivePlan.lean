import ExpressionRules

namespace Sigfactory.CoreRuby.Chain

/-- The plan decoder supplies the two reach tables, the program and query.
Keep the initial nil in an instance variable's type, even before its first write. -/
def dispatch (rule : String) (gamma : List String) (reach sub : Reach)
    (p : Program) (owner item : String) : Option String :=
  match rule with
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
