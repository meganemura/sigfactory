import SelectorBinding

namespace Sigfactory.MissingBinding
open NewBinding

-- A standard method_missing(name,*args) handler has already consumed
-- the missing name. Drop leading arguments, then append plain values.
def edit (args : List Nat) (skip : Nat) (extra : List Nat) :=
  args.drop skip ++ extra

theorem count (args : List Nat) (skip : Nat) (extra : List Nat) :
    (edit args skip extra).length = args.length - skip + extra.length := by
  simp [edit]

inductive Tail where
  | plain
  | flagged (keys : List String)
  | unknown

-- A flagged Hash may become keywords on a final splat. Unknown keys
-- range over all lists, including empty. This is an entry test only.
-- With **nil and a nonempty flagged hash, Ruby 3.4 may instead
-- bind positionally. Overapproximate across parameter layouts.
def normalized (k : Keywords) (keys : List String) : Keywords :=
  match k with
  | .forbid => if keys.isEmpty then .forbid else .hash
  | _ => k

def possible (n : Nat) (tail : Tail) (s : Shape) (k : Keywords) : Prop :=
  match n, tail with
  | 0, _ => Binds s k 0 []
  | m+1, .plain => Binds s k (m+1) []
  | m+1, .flagged keys => Binds s (normalized k keys) m keys
  | m+1, .unknown => Binds s k (m+1) [] ∨ ∃ keys, Binds s k m keys

def keep (n : Nat) (tail : Tail) (s : Shape) (k : Keywords) : Bool :=
  match n, tail with
  | 0, _ => takes s k 0 []
  | m+1, .plain => takes s k (m+1) []
  | m+1, .flagged keys => takes s (normalized k keys) m keys
  | m+1, .unknown =>
    takes s k (m+1) [] || takes s k m (match k with
      | .named req _ _ => req
      | _ => [])

theorem exact (n tail s k) : keep n tail s k = true ↔ possible n tail s k := by
  cases n with
  | zero => exact exact_shape _ _ _ _
  | succ m =>
    cases tail with
    | plain | flagged => exact exact_shape _ _ _ _
    | unknown =>
      simp only [keep, possible, Bool.or_eq_true, exact_shape]
      constructor
      · exact fun h => h.imp_right (fun h => ⟨_,h⟩)
      · rintro (h | ⟨keys,h⟩)
        · exact .inl h
        cases k with
        | hash =>
          by_cases e : keys = []
          · subst keys; exact .inr h
          · left; simpa [Binds, e] using h
        | forbid =>
          right
          exact ⟨rfl,h.2⟩
        | named req opt rest =>
          right
          exact ⟨h.1, fun _ mem => mem, .inr (fun _ mem => .inl mem)⟩

theorem widen (m s k keys) (hit : Binds s k m keys) :
    keep (m+1) .unknown s k = true :=
  (exact _ _ _ _).mpr (.inr ⟨keys,hit⟩)

theorem flaggedIncluded (m s k keys)
    (hit : keep (m+1) (.flagged keys) s k = true) :
    keep (m+1) .unknown s k = true := by
  rw [exact] at hit ⊢
  cases k with
  | hash | named => exact .inr ⟨keys,hit⟩
  | forbid =>
    cases keys with
    | nil => exact .inr ⟨[],hit⟩
    | cons key rest => exact .inl ⟨rfl,hit⟩

#print axioms flaggedIncluded
#print axioms exact
#print axioms widen
end Sigfactory.MissingBinding
