-- One selector on a supplied Ruby lookup chain in precedence order.
-- An identifier denotes a particular definition, not just its owner.
namespace Lookup

inductive Slot where
  | miss
  | blocked
  | body (id : Nat)
  deriving DecidableEq

def resolve : List Slot → Option Nat
  | [] => none
  | .miss :: rest => resolve rest
  | .blocked :: _ => none
  | .body id :: _ => some id

-- A certificate names an index and the reviewed definition at that index.
def accepts : List Slot → Nat → Nat → Bool
  | .body id :: _, 0, expected => id == expected
  | .miss :: rest, i+1, expected => accepts rest i expected
  | _, _, _ => false

theorem sound {chain : List Slot} {i id : Nat} (ok : accepts chain i id = true) :
    resolve chain = some id := by
  induction chain generalizing i with
  | nil => cases i <;> contradiction
  | cons slot rest ih =>
    cases slot <;> cases i <;> simp [accepts, resolve] at ok ⊢
    · exact ih ok
    · exact ok

theorem complete {chain : List Slot} {id : Nat} (h : resolve chain = some id) :
    ∃ i, accepts chain i id = true := by
  induction chain with
  | nil => contradiction
  | cons slot rest ih =>
    cases slot with
    | miss =>
      obtain ⟨i, ok⟩ := ih h
      exact ⟨i+1, ok⟩
    | blocked => contradiction
    | body n =>
      simp [resolve] at h
      exact ⟨0, by simp [accepts, h]⟩

-- Only slots up to and including the winner are needed for reuse.
theorem stable {chain fresh : List Slot} {i id : Nat}
    (ok : accepts chain i id = true)
    (same : fresh.take (i+1) = chain.take (i+1)) :
    resolve fresh = some id := by
  apply sound (i := i)
  induction i generalizing chain fresh with
  | zero =>
    cases chain <;> cases fresh <;> simp at same <;> try contradiction
    next slot tail head rest =>
      cases same
      cases slot <;> exact ok
  | succ i ih =>
    cases chain <;> cases fresh <;> simp at same <;> try contradiction
    next slot tail head rest =>
      obtain ⟨rfl, eq⟩ := same
      cases head <;> simp [accepts] at ok ⊢
      exact ih ok eq

theorem shadowed :
    resolve [.miss, .body 1] = some 1 ∧
    accepts [.body 2, .body 1] 1 1 = false ∧
    resolve [.blocked, .body 1] = none := by decide

#print axioms sound
#print axioms complete
#print axioms stable
end Lookup
