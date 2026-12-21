import MixinAlias
namespace Sigfactory.ConstantSnapshot
open MixinAlias

-- Input is the ordered lexical search path, including absent candidates.
def lookup (env : Env) : List String → Option (String × String)
  | [] => none
  | s :: rest => match env s with
    | none => lookup env rest
    | some obj => some (s, obj)

def deps (env : Env) : List String → List String
  | [] => []
  | s :: rest => s :: if (env s).isSome then [] else deps env rest

theorem stable (env now : Env) (path)
    (same : ∀ s ∈ deps env path, now s = env s) :
    lookup now path = lookup env path := by
  induction path with
  | nil => rfl
  | cons s rest ih =>
    have head := same s (by simp [deps])
    simp only [lookup, head]
    cases h : env s with
    | some => rfl
    | none => exact ih (fun n mem => same n (by simp [deps, h, mem]))

theorem selected (env path s obj) (h : lookup env path = some (s,obj)) :
    env s = some obj := by
  induction path with
  | nil => contradiction
  | cons x xs ih =>
    cases e : env x with
    | none => exact ih (by simpa [lookup, e] using h)
    | some v =>
      simp [lookup, e] at h
      obtain ⟨rfl, rfl⟩ := h
      exact e

-- The copied object survives rebinding of a different slot.
theorem snapshot (env path s obj dst changed replacement tail)
    (h : lookup env path = some (s,obj)) (other : dst ≠ changed) :
    writes env (.copy dst s :: .bind changed replacement :: .write dst :: tail) =
      writes (set (set env dst (some obj)) changed replacement) (.write dst :: tail) ∧
    set (set env dst (env s)) changed replacement dst = some obj := by
  simp [writes, selected env path s obj h, MixinAlias.set, other]

#print axioms stable
#print axioms snapshot
end Sigfactory.ConstantSnapshot
