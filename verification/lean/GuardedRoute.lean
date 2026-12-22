import GuardedFinder

namespace Sigfactory.GuardedRoute
open GuardedFinder GuardedLocal

-- Project a request to one canonical key. Cache presence is distinct
-- from a cache with a missing key. Outer none in writes means untouched.
abbrev Cell := Option Key

def initial (body query path : Cell) (cache : Option Cell) : Cell :=
  cache.getD (path.orElse fun _ => query.orElse fun _ => body)

def replay (value : Cell) (writes : List (Option Cell)) : Cell :=
  writes.foldl (fun v w => w.getD v) value

theorem stable (v : Cell) (writes : List (Option Cell))
    (clean : ∀ w ∈ writes, w = none) : replay v writes = v := by
  induction writes with
  | nil => rfl
  | cons h t ih =>
    have eq := clean h (by simp)
    subst h
    exact ih (fun w hw => clean w (by simp [hw]))

theorem fromRoute (body query : Cell) (cache : Option Cell)
    (valid : ∀ c, cache = some c → c = some .string)
    (writes : List (Option Cell)) (clean : ∀ w ∈ writes, w = none)
    (g : Bool) (x : Option Result) (k : Key)
    (old : ∀ r, x = some r → r = .row)
    (site : g = true → x = none →
      replay (initial body query (some .string) cache) writes = some k) :
    ∀ r, GuardedLocal.read Option.isSome g x (some (lookup k)) = some r → r = .row := by
  apply guarded [.string] (by decide) g x k old
  intro on empty
  have h := site on empty
  rw [stable _ writes clean] at h
  cases cache with
  | none => simp [initial] at h; simp [h]
  | some c =>
    have eq := valid c rfl
    subst c
    simp [initial] at h
    simp [h]

-- The standard path setter discards the earlier request cache.
def setPath (_prior : Option Cell) : Option Cell := none

theorem reset (body query : Cell) (prior : Option Cell) :
    initial body query (some .string) (setPath prior) = some .string := rfl

example : initial none none (some .string) (some (some .array)) = some .array := rfl
example : replay (some .string) [some (some .array)] = some .array := rfl
#print axioms fromRoute
end Sigfactory.GuardedRoute
