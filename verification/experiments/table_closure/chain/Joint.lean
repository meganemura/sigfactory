/- Structural availability only. Each gate requires both children.
   Larger finite joins are encoded by nesting gates. -/
namespace Chain.Joint

inductive Tree (Key : Type) where
  | known
  | need (key : Key)
  | both (left right : Tree Key)

variable {Key : Type}

def Ready (d : Key → Prop) : Tree Key → Prop
  | .known => True
  | .need k => d k
  | .both l r => Ready d l ∧ Ready d r

def Uses (k : Key) : Tree Key → Prop
  | .known => False
  | .need x => k = x
  | .both l r => Uses k l ∨ Uses k r

theorem support (t : Tree Key) (d : Key → Prop) :
    Ready d t ↔ ∀ k, Uses k t → d k := by
  induction t with
  | known => simp [Ready, Uses]
  | need x => simp [Ready, Uses]
  | both l r hl hr =>
    simp only [Ready, Uses, hl, hr]
    exact ⟨fun h k hk => hk.elim (h.1 k) (h.2 k),
      fun h => ⟨fun k hk => h k (.inl hk), fun k hk => h k (.inr hk)⟩⟩

theorem minimal (t : Tree Key) : Ready (fun k => Uses k t) t :=
  (support t _).mpr (fun _ h => h)

theorem joint {t : Tree Key} {a b : Key} (ha : Uses a t) (hb : Uses b t)
    (hne : a ≠ b) (x : Key) : ¬ Ready (fun k => k = x) t := by
  intro h
  have all := (support t _).mp h
  exact hne ((all a ha).trans (all b hb).symm)

theorem unique {t : Tree Key} {a b : Key} (fresh : ¬ Ready (fun _ => False) t)
    (ha : Ready (fun k => k = a) t) (hb : Ready (fun k => k = b) t) : a = b := by
  apply Classical.byContradiction
  intro neq
  apply fresh
  apply (support t _).mpr
  intro k hk
  exact neq (((support t _).mp ha k hk).symm.trans ((support t _).mp hb k hk))

#print axioms support
#print axioms minimal
#print axioms joint
#print axioms unique
end Chain.Joint
