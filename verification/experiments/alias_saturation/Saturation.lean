import Std

namespace AliasSaturation

inductive Cell where
  | blank
  | known (runner : Nat)
  | wild
deriving DecidableEq

open Cell

def merge : Cell → Cell → Cell
  | a, blank => a
  | blank, b => b
  | known a, known b => if a = b then known a else wild
  | _, _ => wild

theorem assoc (a b c : Cell) : merge (merge a b) c = merge a (merge b c) := by
  cases a <;> cases b <;> cases c <;> simp [merge] <;> grind

theorem aggregate (a : Cell) (writes : List Cell) :
    writes.foldl merge a = merge a (writes.foldl merge blank) := by
  induction writes generalizing a with
  | nil => cases a <;> rfl
  | cons b rest ih =>
    rw [List.foldl_cons, List.foldl_cons, ih (merge a b), assoc]
    have e : merge blank b = b := by cases b <;> rfl
    rw [e, ← ih b]

def fuel : Cell → Nat
  | blank => 2
  | known _ => 1
  | wild => 0

theorem change (a b : Cell) : merge a b = a ∨ fuel (merge a b) < fuel a := by
  cases a <;> cases b <;> simp [merge, fuel]
  rename_i i j
  by_cases h : i = j <;> simp [h]

def left (xs : List Cell) := (xs.map fuel).sum

-- One sweep supplies one aggregate contribution for each fixed slot.
inductive Sweep : List Cell → List Cell → Prop where
  | nil : Sweep [] []
  | cons (a b : Cell) {xs ys} : Sweep xs ys → Sweep (a :: xs) (merge a b :: ys)

theorem progress {xs ys} (h : Sweep xs ys) : ys = xs ∨ left ys < left xs := by
  induction h with
  | nil => exact .inl rfl
  | cons a b h ih =>
    simp only [left, List.map_cons, List.sum_cons] at *
    rcases change a b with e | e <;> rcases ih with t | t
    · simp [e, t]
    · rw [e]; right; omega
    · rw [t]; right; omega
    · right; omega

theorem advance {α : Type} (f : α → α) (n : Nat) (x : α) :
    Nat.repeat f (n+1) x = Nat.repeat f n (f x) := by
  induction n with
  | zero => rfl
  | succ n ih => exact congrArg f ih

theorem stable (step : List Cell → List Cell) (h : ∀ xs, Sweep xs (step xs))
    (xs : List Cell) :
    ∃ n ≤ left xs, step (Nat.repeat step n xs) = Nat.repeat step n xs := by
  rcases progress (h xs) with e | e
  · exact ⟨0, Nat.zero_le _, e⟩
  · obtain ⟨n, bound, done⟩ := stable step h (step xs)
    exact ⟨n+1, by omega, by rw [advance]; exact done⟩
termination_by left xs

theorem empty_budget (n : Nat) : left (List.replicate n blank) = 2 * n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp [List.replicate_succ, left, fuel] at *
    omega

example : merge (known 0) (known 1) = wild := rfl
end AliasSaturation
