import Branch

namespace ShowCall
open Constructor Fields Lifetime Branch

-- Abstract normal results of the generated Rails reader contracts.
-- None from first! denotes an interrupted lookup, never a nil document.
structure Rails where
  firstBang : Option Nat
  beforeCall : Nat → Bool
  current : Option Nat
  present : Nat → Bool
  github : Nat → Option String
  path : Nat → Option String

def username (r : Rails) : Option String :=
  match r.current with
  | none => some "<your name>"
  | some user => if r.present user then r.github user else some "<your name>"

-- Preserve a nil-valued reader as a supplied keyword. The outer option
-- records whether the assignment is reached.
def keywords (r : Rails) : Option (Option String × Option String) := do
  let doc ← r.firstBang
  guard (r.beforeCall doc)
  pure (username r, r.path doc)

-- Reify the two observed values for the tag-and-text semantics. Only
-- text is observable here, so equal strings may occupy distinct slots.
def token (slot : Nat) (s : Option String) := if s.isSome then slot + 1 else 0
def classify : Nat → Tag := fun _ => .str

def contents (name path : Option String) (n : Nat) :=
  if n = 1 then name.getD "" else path.getD ""

theorem admitted (slot : Nat) (s : Option String) :
    tag classify (token slot s) ∈ nullable.tags := by
  cases s <;> simp [tag, classify, token, nullable, Ty.tags]

theorem reads (name path : Option String) :
    observe classify (contents name path) (fun _ => token 0 name) 0 0 = some (name.getD "") ∧
    observe classify (contents name path) (fun _ => token 1 path) 2 0 = some (path.getD "") := by
  cases name <;> cases path <;> exact ⟨rfl,rfl⟩

def assign (body : List Copy) (u p x y : Nat) (r : Rails) : Option Value := do
  let (name, path) ← keywords r
  let fresh := run (bind x y (token 0 name) (token 1 path)) body (fun _ => 0)
  evaluate (observe classify (contents name path) fresh) u p

theorem interrupted (r : Rails) (h : keywords r = none)
    (body : List Copy) (u p x y : Nat) : assign body u p x y r = none := by
  simp [assign, h]

theorem show_to_branch {body : List Copy} {u p x y : Nat} {sites : List Access}
    (user : Stable body u x nullable nullable sites)
    (path : Stable body p y nullable nullable sites) (distinct : x ≠ y)
    (r : Rails) (doc : Nat) (found : r.firstBang = some doc) (ok : r.beforeCall doc = true) :
    tag classify (token 0 (username r)) ∈ nullable.tags ∧
    tag classify (token 1 (r.path doc)) ∈ nullable.tags ∧
    ∃ s, assign body u p x y r = some (.string s) := by
  have hx := admitted 0 (username r)
  have hy := admitted 1 (r.path doc)
  refine ⟨hx, hy, ?_⟩
  have call := constructed user path distinct classify _ _ [] (contents (username r) (r.path doc))
    hx hy (by simp [Covered])
  simpa [assign, keywords, found, ok, guard, replay] using call

#print axioms show_to_branch
end ShowCall
