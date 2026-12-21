import KeywordTransfer
namespace Sigfactory.KeywordAliasAst
open KeywordTransfer

-- Straight-line fragment. Every admitted local denotes the original packet.
inductive Stmt where
  | copy (dst src : Nat)
  | clear (receiver : Nat)
  | delete (receiver label : Nat)

def eval (key last : Nat) (locals : List Nat) (field : Option Nat) :
    List Stmt → Option (Option Nat)
  | [] => if last ∈ locals then some field else none
  | .copy dst src :: tail =>
    if src ∈ locals then eval key last (dst :: locals) field tail else none
  | .clear r :: tail =>
    if r ∈ locals then eval key last locals none tail else none
  | .delete r k :: tail =>
    if r ∈ locals then eval key last locals (if k = key then none else field) tail else none

def lower (key last : Nat) (locals : List Nat) (acc : List Effect) :
    List Stmt → Option (List Effect)
  | [] => if last ∈ locals then some acc else none
  | .copy dst src :: tail =>
    if src ∈ locals then lower key last (dst :: locals) acc tail else none
  | .clear r :: tail =>
    if r ∈ locals then lower key last locals (.replace none :: acc) tail else none
  | .delete r k :: tail =>
    if r ∈ locals then
      lower key last locals ((if k = key then .replace none else .away) :: acc) tail
    else none

theorem preserves (key last locals acc stmts tag allowed initial field)
    (inv : keeps tag allowed initial acc = valid tag allowed field) :
    (lower key last locals acc stmts).map (keeps tag allowed initial) =
      (eval key last locals field stmts).map (valid tag allowed) := by
  induction stmts generalizing locals acc field with
  | nil => simp [lower, eval, inv]
  | cons stmt tail ih =>
    cases stmt with
    | copy dst src =>
      by_cases h : src ∈ locals
      · simpa [lower, eval, h] using ih (dst :: locals) acc field inv
      · simp [lower, eval, h]
    | clear r =>
      by_cases h : r ∈ locals
      · simpa [lower, eval, h] using ih locals (.replace none :: acc) none rfl
      · simp [lower, eval, h]
    | delete r k =>
      by_cases h : r ∈ locals
      · by_cases eq : k = key
        · simpa [lower, eval, h, eq] using ih locals (.replace none :: acc) none rfl
        · simpa [lower, eval, h, eq] using ih locals (.away :: acc) field inv
      · simp [lower, eval, h]

#print axioms preserves
end Sigfactory.KeywordAliasAst
