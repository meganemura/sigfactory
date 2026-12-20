import Dispatch
import Owned

namespace OwnedDispatch
open Lookup Owned Substitution

-- Definition IDs are assigned by the reviewed core-method inventory.
-- 1 String#to_s, 2 String#strip, 3 Regexp#to_s, 4 String#gsub, 5 String#gsub!
structure Evidence where
  chain : List Slot
  index : Nat

def check (e : Evidence) (id : Nat) := accepts e.chain e.index id

def selected (e : Evidence) : Producer :=
  match resolve e.chain with
  | some 2 => .strip
  | some 3 => .regexpText
  | _ => .reuse

structure Calls where
  conversion : Evidence
  source : Evidence
  original : Evidence
  edited : Evidence

def expected (pat : Owned.Pattern) : Nat × Nat :=
  match pat with
  | .punctuationEnd => (1, 2)
  | .regexpWrapper => (3, 3) -- the conversion itself produces the receiver

def valid (c : Calls) (pat : Owned.Pattern) :=
  check c.conversion (expected pat).1 && check c.source (expected pat).2 &&
  check c.original 4 && check c.edited 5

def winners (c : Calls) (pat : Owned.Pattern) : Prop :=
  resolve c.conversion.chain = some (expected pat).1 ∧
  resolve c.source.chain = some (expected pat).2 ∧
  resolve c.original.chain = some 4 ∧ resolve c.edited.chain = some 5

theorem dispatch {c : Calls} {pat : Owned.Pattern} (ok : valid c pat = true) :
    winners c pat := by
  simp only [valid, Bool.and_eq_true] at ok
  exact ⟨sound ok.1.1.1, sound ok.1.1.2, sound ok.1.2, sound ok.2⟩

theorem checked {c : Calls} {pat : Owned.Pattern} (ok : valid c pat = true)
    (w : World) (s : Text) (old : Nat) (rewrite : Text → Text) :
    let r := produce w s old (selected c.source)
    let updated := write w.heap r.ref (rewrite r.text)
    winners c pat ∧ Exclusive w r ∧
    destructive pat rewrite r = some (some (rewrite r.text)) ∧
    updated r.ref = rewrite r.text ∧ ∀ k ∈ w.live, updated k = w.heap k := by
  have h := dispatch ok
  have good : eligible (selected c.source) pat = true := by
    unfold selected
    rw [h.2.1]
    cases pat <;> rfl
  exact ⟨h, change good w s old rewrite⟩

-- A cached result is reusable only while each observed lookup prefix
-- still selects its reviewed implementation.
theorem refresh {e : Evidence} {id : Nat} (ok : check e id = true)
    (fresh : List Slot) (same : Dispatch.reusable e.chain fresh e.index = true) :
    resolve fresh = some id := Dispatch.preserved ok same

def sameSlot (a b : Evidence) :=
  decide (a.index = b.index) && Dispatch.reusable a.chain b.chain a.index

def unchanged (a b : Calls) :=
  sameSlot a.conversion b.conversion && sameSlot a.source b.source &&
  sameSlot a.original b.original && sameSlot a.edited b.edited

theorem keep {a b : Evidence} {id : Nat} (ok : check a id = true)
    (same : sameSlot a b = true) : check b id = true := by
  simp only [sameSlot, Bool.and_eq_true, decide_eq_true_eq, Dispatch.guard] at same
  unfold check
  rw [← same.1]
  have aux : ∀ (xs : List Slot) (i : Nat),
      accepts (xs.take (i+1)) i id = accepts xs i id := by
    intro xs i
    induction i generalizing xs with
    | zero => cases xs with
      | nil => rfl
      | cons h t => cases h <;> rfl
    | succ i ih =>
      cases xs with
      | nil => rfl
      | cons h t => cases h <;> simp [accepts, ih]
  rw [← aux, same.2, aux]
  exact ok

theorem guarded {baseline : Calls} {pat : Owned.Pattern} (ok : valid baseline pat = true)
    (actual : Calls) (guard : unchanged baseline actual = true) :
    valid actual pat = true := by
  simp only [valid, unchanged, Bool.and_eq_true] at ok guard ⊢
  exact ⟨⟨⟨keep ok.1.1.1 guard.1.1.1, keep ok.1.1.2 guard.1.1.2⟩,
    keep ok.1.2 guard.1.2⟩, keep ok.2 guard.2⟩

example : check ⟨[.body 9, .body 2], 1⟩ 2 = false := by decide
example : check ⟨[.blocked, .body 5], 1⟩ 5 = false := by decide
example : selected ⟨[.miss, .body 9], 1⟩ = .reuse := by decide
#print axioms checked
end OwnedDispatch
