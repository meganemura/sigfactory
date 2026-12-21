import MixinAst

namespace Sigfactory.MixinBranch
open MixinAst DispatchEffects

structure Diamond where
  before : List Stmt
  yes : List Stmt
  no : List Stmt
  after : List Stmt

def path (d : Diamond) (flag : Bool) :=
  d.before ++ (if flag then d.yes else d.no) ++ d.after

def check (q region env d) :=
  accepts q region env (path d true) && accepts q region env (path d false)

theorem exactPaths (q region env d) :
    check q region env d = true ↔ ∀ flag, accepts q region env (path d flag) = true := by
  rw [check, Bool.and_eq_true_iff]
  constructor
  · intro h flag
    cases flag
    · exact h.2
    · exact h.1
  · exact fun h => ⟨h true, h false⟩

theorem allSafe (q region env d rows root)
    (ok : closed rows region = true) (inside : root ∈ region)
    (accepted : check q region env d = true) (flag : Bool) :
    ∃ log, run env (path d flag) = some log ∧ ¬ Reaches (rows ++ project q log) root :=
  sound _ _ _ _ _ _ ok inside ((exactPaths _ _ _ _).mp accepted flag)

#print axioms allSafe
end Sigfactory.MixinBranch
