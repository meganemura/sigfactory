import DelegateWindow
namespace Sigfactory.ConditionalEdits
open ReflectionEdit DelegateWindow

-- Guards are pure and total. Branches see the state after prior writes.
inductive Program where
  | skip
  | write (e : Edit)
  | seq (first second : Program)
  | branch (test : State → Bool) (yes no : Program)

def effects : Program → List Edit
  | .skip => []
  | .write e => [e]
  | .seq x y | .branch _ x y => effects x ++ effects y

def log (s : State) : Program → List Edit
  | .skip => []
  | .write e => [e]
  | .seq x y =>
    let xs := log s x
    xs ++ log (xs.foldl applyEdit s) y
  | .branch test yes no => if test s then log s yes else log s no

theorem covered (p : Program) (s : State) : ∀ e ∈ log s p, e ∈ effects p := by
  induction p generalizing s with
  | skip => simp [log]
  | write => simp [log, effects]
  | seq x y hx hy =>
    intro e h
    simp only [log, List.mem_append] at h
    exact List.mem_append.mpr (h.imp (hx s e) (hy _ e))
  | branch t x y hx hy =>
    intro e h
    rw [log] at h
    split at h
    · exact List.mem_append.mpr (.inl (hx s e h))
    · exact List.mem_append.mpr (.inr (hy s e h))

theorem preserved (p : Program) (s : State) (ok : (effects p).all (safe s) = true) :
    ∀ pre post, log s p = pre ++ post →
      observe (true, s) = observe (true, pre.foldl applyEdit s) :=
  (recheck _ _).mp ((unordered _ _).mp ok _ (covered p s))

#print axioms preserved
end Sigfactory.ConditionalEdits
