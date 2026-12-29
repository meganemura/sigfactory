namespace Chain.Backbone
variable {S A : Type}
abbrev Table (S A : Type) := S → A → Prop
def Below (x y : Table S A) := ∀ s a, x s a → y s a

def iterate (f : Table S A → Table S A) (x : Table S A) : Nat → Table S A
  | 0 => x
  | n+1 => f (iterate f x n)

theorem sandwich (lo hi : Table S A → Table S A) (t : Table S A)
    (lower : ∀ x, Below x t → Below (lo x) t)
    (upper : ∀ x, Below t x → Below t (hi x)) (n : Nat) :
    Below (iterate lo (fun _ _ => False) n) t ∧
    Below t (iterate hi (fun _ _ => True) n) := by
  induction n with
  | zero => exact ⟨fun _ _ h => False.elim h, fun _ _ _ => trivial⟩
  | succ n ih => exact ⟨lower _ ih.1, upper _ ih.2⟩

theorem fixed {l t u : Table S A} (low : Below l t) (high : Below t u)
    (s : S) (same : ∀ a, l s a ↔ u s a) (a : A) : t s a ↔ l s a :=
  ⟨fun h => (same a).mpr (high s a h), low s a⟩

#print axioms sandwich
#print axioms fixed
end Chain.Backbone
