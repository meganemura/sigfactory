import ConstantSnapshot
namespace Sigfactory.MixinPath
open ConstantSnapshot MixinAlias

-- Only the head searches lexical scopes. Subsequent segments use
-- the resolved object identity, including when reached via an alias.
def walk (env : Env) (obj : String) : List String → Option String
  | [] => some obj
  | name :: rest => (env (obj ++ "::" ++ name)).bind (fun child => walk env child rest)

def reads (env : Env) (obj : String) : List String → List String
  | [] => []
  | name :: rest =>
    let slot := obj ++ "::" ++ name
    slot :: match env slot with
      | none => []
      | some child => reads env child rest

theorem unchanged (env now : Env) (obj rest)
    (same : ∀ s ∈ reads env obj rest, now s = env s) :
    walk now obj rest = walk env obj rest := by
  induction rest generalizing obj with
  | nil => rfl
  | cons name rest ih =>
    have head := same (obj ++ "::" ++ name) (by simp [reads])
    simp only [walk, head]
    cases h : env (obj ++ "::" ++ name) with
    | none => rfl
    | some child =>
      exact ih child (fun n mem => same n (by simp [reads, h, mem]))

def resolve (env : Env) (path rest : List String) :=
  (lookup env path).bind (fun hit => walk env hit.2 rest)

theorem reuse (env now : Env) (path rest)
    (same : ∀ s ∈ deps env path, now s = env s)
    (tail : ∀ slot obj, lookup env path = some (slot,obj) →
      ∀ s ∈ reads env obj rest, now s = env s) :
    resolve now path rest = resolve env path rest := by
  unfold resolve
  rw [stable env now path same]
  cases h : lookup env path with
  | none => rfl
  | some pair =>
    obtain ⟨slot,obj⟩ := pair
    exact unchanged env now obj rest (tail slot obj h)

#print axioms reuse
end Sigfactory.MixinPath
