import DispatchEffects
namespace Sigfactory.EvalPrefix
open DispatchEffects

-- Installation precedes method_added. A hook may abort the remaining
-- definitions. Include its effects even on the failing step.
structure Step where
  name : String
  hook : String

inductive Run : List Step → List Step → Prop where
  | stop (rest) : Run rest []
  | install (s rest done) : Run rest done → Run (s :: rest) (s :: done)

def check (plan : List Step) (rows : List Row) (safe : List String) :=
  closed rows safe && plan.all (fun s => safe.contains s.hook)

theorem bounded (plan done rows safe) (ok : check plan rows safe = true)
    (run : Run plan done) :
    ∀ s ∈ done, s ∈ plan ∧ ¬ Reaches rows s.hook := by
  have sub : ∀ s ∈ done, s ∈ plan := by
    clear ok
    induction run with
    | stop => simp
    | install _ _ _ _ ih =>
      intro x hx
      rcases List.mem_cons.mp hx with h | h
      · exact List.mem_cons.mpr (.inl h)
      · exact List.mem_cons.mpr (.inr (ih x h))
  obtain ⟨cl, all⟩ := Bool.and_eq_true_iff.mp ok
  intro s mem
  have inside := sub s mem
  exact ⟨inside, fun bad => excludes rows safe cl _ bad
    (by simpa using List.all_eq_true.mp all s inside)⟩

example : check [⟨"x", "added"⟩] [] [] = false := by decide
example : check [⟨"x", "added"⟩] [⟨"added",true,[]⟩] ["added"] = false := by decide
#print axioms bounded
end Sigfactory.EvalPrefix
