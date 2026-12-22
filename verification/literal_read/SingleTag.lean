import LiteralRead
namespace LiteralRead

-- Constrain successful bindings only. Absence may raise.
def Compatible (tag : String) (s : Store) : Prop :=
  ∀ i t, s i = some t → t = tag

theorem preserve (tag : String) (s : Store) (edits : List Edit)
    (initial : Compatible tag s)
    (writes : ∀ i t, (i, some t) ∈ edits → t = tag) :
    Compatible tag (run s edits) := by
  induction edits generalizing s with
  | nil => exact initial
  | cons e es ih =>
    obtain ⟨k,v⟩ := e
    apply ih
    · intro i t h
      dsimp at h
      split at h
      · subst v
        exact writes k t (by simp)
      · exact initial i t h
    · exact fun i t h => writes i t (by simp [h])

theorem successful (tag : String) (s : Store) (path : List Nat)
    (ok : Compatible tag s) (t : String) (h : lookup s path = some t) :
    t = tag := by
  induction path with
  | nil => simp [lookup] at h
  | cons i rest ih =>
    cases e : s i with
    | none => exact ih (by simpa [lookup,e] using h)
    | some u =>
      have eq : u = t := by simpa [lookup,e] using h
      exact eq.symm.trans (ok i u e)

def readOr (s : Store) (path : List Nat) (fallback : Option String) : Option String :=
  (lookup s path).orElse fun _ => fallback

theorem readOr_safe (tag : String) (s : Store) (path : List Nat)
    (es : List Edit) (fb : Option String)
    (initial : Compatible tag s)
    (writes : ∀ i t, (i, some t) ∈ es → t = tag)
    (missing : ∀ t, fb = some t → t = tag)
    (t : String) (h : readOr (run s es) path fb = some t) : t = tag := by
  unfold readOr at h
  cases e : lookup (run s es) path with
  | none => exact missing t (by simpa [e] using h)
  | some u =>
    exact successful tag _ path (preserve tag s es initial writes) t (by simpa [e] using h)
#print axioms readOr_safe
end LiteralRead
