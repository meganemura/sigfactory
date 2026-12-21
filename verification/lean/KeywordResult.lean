import KeywordAliasAst
namespace Sigfactory.KeywordResult
open KeywordAliasAst KeywordTransfer

-- Token zero denotes nil. Missing is a nil result but not a present field.
def returns (tag : Nat → Nat) (allowed : List Nat) (field : Option Nat) :=
  allowed.contains (tag (field.getD 0))

def result (tag : Nat → Nat) (allowed : List Nat) (initial : Option Nat) :
    List Effect → Bool
  | [] => returns tag allowed initial
  | .away :: xs => result tag allowed initial xs
  | .replace v :: _ => returns tag allowed v
  | .unknown :: _ => false

theorem preserves (key last locals acc stmts tag allowed initial field)
    (inv : result tag allowed initial acc = returns tag allowed field) :
    (lower key last locals acc stmts).map (result tag allowed initial) =
      (eval key last locals field stmts).map (returns tag allowed) := by
  exact project _ _ (fun _ => rfl) (fun _ => rfl) _ _ _ _ _ _ inv

#print axioms preserves
end Sigfactory.KeywordResult
