import PermitPairs
namespace Sigfactory.PermitPolicy
open PermitOrder PermitPairs StrongParameters PermitSuffix

def rejected (input exempt kept : List Nat) :=
  input.filter fun k => !kept.contains k && !exempt.contains k

theorem cause (input exempt kept : List Nat) (k : Nat) :
    k ∈ rejected input exempt kept ↔ k ∈ input ∧ k ∉ kept ∧ k ∉ exempt := by
  simp [rejected]

variable (names : Nat → Name) (kind : Nat → Input) (token : Nat → Nat)
  (ks input exempt : List Nat) (key id : Nat)

def errors (strict : Bool) (fs : List Nat) :=
  if strict then rejected input exempt (order names ks fs) else []

def outcome (strict : Bool) (fs : List Nat) : Sum (List Nat) (List (Nat × Option Nat)) :=
  let bad := errors names ks input exempt strict fs
  if bad = [] then .inr (pairs names kind token ks key id fs) else .inl bad

theorem same (p q : Bool) (a b : List Nat)
    (complete : ∀ i, i ∈ ks ↔ permittedScalar (kind i) = true) :
    outcome names kind token ks input exempt key id p a =
      outcome names kind token ks input exempt key id q b ↔
    errors names ks input exempt p a = errors names ks input exempt q b ∧
    (errors names ks input exempt p a = [] →
      write (order names ks a) key = write (order names ks b) key) := by
  simp only [outcome]
  rw [← PermitPairs.exact names kind token ks key id a b complete]
  split <;> split <;> simp_all

#print axioms same
end Sigfactory.PermitPolicy
