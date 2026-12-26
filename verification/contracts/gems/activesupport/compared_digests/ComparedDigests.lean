/- What the two comparisons of `ActiveSupport::SecurityUtils` give, for
   every pair of texts.

   A text is its list of bytes. The fixed comparison raises for two lengths
   (`none`) and else gives whether no byte differs. `secure_compare` asks
   the lengths first, so it never raises and always gives a Bool. -/
namespace Sigfactory.ComparedDigests

/-- The Ruby body: `res` stays 0 where each pair of bytes is equal. -/
def differs : List Nat → List Nat → Bool
  | x :: xs, y :: ys => x != y || differs xs ys
  | _, _ => false

def fixed (a b : List Nat) : Option Bool := if a.length = b.length then some (!differs a b) else none

def compare (a b : List Nat) : Option Bool := if a.length = b.length then fixed a b else some false

theorem compare_never_raises (a b : List Nat) : ∃ answer, compare a b = some answer := by
  unfold compare fixed
  split <;> simp

theorem differs_iff (a : List Nat) : ∀ b, a.length = b.length → (differs a b = false ↔ a = b) := by
  induction a with
  | nil => intro b h; cases b <;> simp_all [differs]
  | cons x xs ih =>
    intro b h
    cases b with
    | nil => simp at h
    | cons y ys =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at h
      simp [differs, ih ys h]

theorem compare_is_equality (a b : List Nat) : compare a b = some true ↔ a = b := by
  unfold compare fixed
  split
  · next h => simp [differs_iff a b h]
  · next h => simp; intro e; exact h (by rw [e])

def pairs : List (List Nat × List Nat) :=
  [([112, 97, 105, 100], [112, 97, 105, 100]), ([112, 97, 105, 100], [112, 97, 105, 110]), ([112, 97, 105, 100], [112, 97, 121]), ([], [])]

def agrees (compared fixedOnes : List (Option Bool)) : Bool :=
  compared == pairs.map (fun p => compare p.1 p.2) && fixedOnes == pairs.map (fun p => fixed p.1 p.2)

theorem agrees_sound (compared fixedOnes : List (Option Bool)) (h : agrees compared fixedOnes = true) :
    compared = pairs.map (fun p => compare p.1 p.2) ∧ fixedOnes = pairs.map (fun p => fixed p.1 p.2) := by
  simpa [agrees] using h

end Sigfactory.ComparedDigests
