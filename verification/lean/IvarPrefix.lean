import IvarCallbackEntry
namespace Sigfactory.IvarPrefix
open IvarCopy IvarCallbackEntry

-- Abstract store indexed by ivar name. Stop at receiver capture.
abbrev Store := String → Tag
inductive Prefix where
  | receiver
  | literal (name : String) (rest : Prefix)
  | assignRhs (rest : Prefix)
  | receiverOf (rest : Prefix)
  | predicate (rest : Prefix)

def eval (v : Tag) (s : Store) (slot : String) : Prefix → Tag
  | .receiver => s slot
  | .literal k p => eval v (fun j => if j = k then v else s j) slot p
  | .assignRhs p => eval v s slot p
  | .receiverOf p => eval v s slot p
  | .predicate p => eval v s slot p

def clean (slot : String) : Prefix → Bool
  | .receiver => true
  | .literal k p => (slot != k) && clean slot p
  | .assignRhs p | .receiverOf p | .predicate p => clean slot p

theorem unchanged (v : Tag) (s : Store) (slot : String) (p : Prefix)
    (ok : clean slot p = true) : eval v s slot p = s slot := by
  induction p generalizing s with
  | literal k p ih =>
    simp [clean] at ok
    rw [eval, ih _ ok.2]
    simp [ok.1]
  | _ => simp_all [eval, clean]

theorem present (v : Tag) (s : Store) (slot : String) (missing : Outcome) (p : Prefix)
    (ok : clean slot p = true) (halts : missing.performed = true)
    (entered : continues (gate (decide (s slot ≠ .missing)) missing)) :
    eval v s slot p ≠ .missing := by
  rw [unchanged v s slot p ok]
  exact entry _ missing halts entered

#print axioms present
end Sigfactory.IvarPrefix
