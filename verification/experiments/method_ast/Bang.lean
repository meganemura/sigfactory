import Substitution
import Columns

namespace Bang
open Branch Fields ShowCall

-- The receiver is a newly allocated interpolation buffer. Frozen
-- receivers raise (none), while a miss returns Ruby nil (some .nil).
def hit (c : Char) := !(c.isAlphanum || c == '_')

def bang (frozen : Bool) (s : String) : Option Value :=
  if frozen then none
  else if s.toList.any hit then some (.string (sanitize s))
  else some .nil

theorem mandatory (a b : String) :
    (a ++ ("-update-docs-" ++ (b ++ "-for-pr"))).toList.any hit = true := by
  have fixed := Substitution.mandatory hit
    [.hole 0, .literal "-update-docs-".toList, .hole 1, .literal "-for-pr".toList]
    (fun i => if i = 0 then a.toList else b.toList) (by decide)
  simpa only [String.toList_append, Substitution.render, List.append_nil,
    ↓reduceIte, Nat.one_ne_zero] using fixed

-- Model the receiver write separately from the returned text.
abbrev Heap := Nat → String

def mutate (heap : Heap) (slot : Nat) (s : String) : Heap :=
  fun k => if k = slot then sanitize s else heap k

theorem isolated (heap : Heap) (slot : Nat) (live : List Nat)
    (fresh : slot ∉ live) (s : String) :
    mutate heap slot s slot = sanitize s ∧
    ∀ k ∈ live, mutate heap slot s k = heap k := by
  refine ⟨by simp [mutate], ?_⟩
  intro k hk
  have ne : k ≠ slot := by intro h; exact fresh (h ▸ hk)
  simp [mutate, ne]

def changed (obs : Observe) (u p : Nat) : Option Value := do
  let s ← build obs 0 "" [.hole u, .text "-update-docs-", .hole p, .text "-for-pr"]
  bang false s

theorem bang_hit (a b : String) :
    bang false (a ++ ("-update-docs-" ++ (b ++ "-for-pr"))) =
    gsub (.string (a ++ ("-update-docs-" ++ (b ++ "-for-pr")))) := by
  unfold bang
  rw [mandatory]
  rfl

theorem receiver_effect (heap : Heap) (slot : Nat) (live : List Nat)
    (fresh : slot ∉ live) (a b : String) :
    let input := a ++ ("-update-docs-" ++ (b ++ "-for-pr"))
    let updated := mutate heap slot input
    bang false input = some (.string (updated slot)) ∧
      ∀ k ∈ live, updated k = heap k := by
  obtain ⟨here, rest⟩ := isolated heap slot live fresh (a ++ ("-update-docs-" ++ (b ++ "-for-pr")))
  dsimp only
  rw [here, bang_hit]
  exact ⟨rfl, rest⟩

#print axioms receiver_effect
theorem same (obs : Observe) (u p : Nat) : changed obs u p = evaluate obs u p := by
  unfold changed evaluate
  rw [build_eq]
  cases hu : obs 0 u <;> cases hp : obs 2 p <;>
    simp [interpolate, hu, hp, bang_hit]

def after (body : List Copy) (u p x y : Nat) (r : Rails) : Option Value := do
  let (name, path) ← keywords r
  let fresh := run (Branch.bind x y (token 0 name) (token 1 path)) body (fun _ => 0)
  changed (observe classify (contents name path) fresh) u p

theorem assignment (body : List Copy) (u p x y : Nat) (r : Rails) :
    after body u p x y r = assign body u p x y r := by
  simp [after, assign, same]

open Columns Constructor Lifetime

theorem verified_change {body : List Copy} {u p x y : Nat} {sites : List Access}
    (user : Stable body u x nullable nullable sites)
    (path : Stable body p y nullable nullable sites) (distinct : x ≠ y)
    (users docs : Decl) (uk : users.kind = .string) (dk : docs.kind = .string)
    (session : Option Cell) (visible completed : Bool) (ok : completed = true) (rows : List Row) (key : Option Nat)
    (usersOk : ∀ v, session = some v → conforms (compile users) v)
    (docsOk : ∀ r ∈ rows, conforms (compile docs) r.value)
    (doc : Row) (found : select rows key = some doc) :
    key = some doc.id ∧ ∃ github file s,
      login session = some github ∧ read doc.value = some file ∧
      assign body u p x y (controller doc session visible completed github file) = some (.string s) ∧
      after body u p x y (controller doc session visible completed github file) = some (.string s) := by
  obtain ⟨keyOk, github, file, s, gu, fp, old⟩ :=
    database_to_branch user path distinct users docs uk dk session visible completed ok
      rows key usersOk docsOk doc found
  exact ⟨keyOk, github, file, s, gu, fp, old, (assignment ..).trans old⟩

#print axioms verified_change
#guard bang false "abc" == some .nil
#guard bang false "-" == some (.string "-")
#guard bang true "-" == none
#print axioms assignment
#print axioms isolated
end Bang
