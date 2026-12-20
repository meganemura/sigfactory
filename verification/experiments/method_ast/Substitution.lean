namespace Substitution

abbrev Text := List Char
inductive Part where
  | literal (s : Text)
  | hole (id : Nat)

abbrev Inputs := Nat → Text
def render (v : Inputs) : List Part → Text
  | [] => []
  | .literal s :: ps => s ++ render v ps
  | .hole i :: ps => v i ++ render v ps

abbrev Pattern := Char → Bool
def check (hit : Pattern) (ps : List Part) :=
  (render (fun _ => []) ps).any hit

theorem mandatory (hit : Pattern) (ps : List Part) (v : Inputs)
    (ok : check hit ps = true) : (render v ps).any hit = true := by
  unfold check at ok
  induction ps with
  | nil => exact ok
  | cons part rest ih =>
    cases part with
    | literal s =>
      simp only [render, List.any_append, Bool.or_eq_true] at ok ⊢
      exact ok.imp_right ih
    | hole i =>
      simp only [render, List.nil_append] at ok
      simp only [render, List.any_append, ih ok, Bool.or_true]

def replace (hit : Pattern) (replacement input : Text) :=
  input.flatMap fun c => if hit c then replacement else [c]

-- The outer option represents normal completion. A successful miss
-- returns Ruby nil. The rewrite requires a mutable fresh buffer.
def destructive (hit : Pattern) (replacement input : Text) (frozen : Bool) :
    Option (Option Text) :=
  if frozen then none
  else if input.any hit then some (some (replace hit replacement input))
  else some none

def Same (hit : Pattern) (replacement : Text) (ps : List Part) :=
  ∀ v, destructive hit replacement (render v ps) false =
    some (some (replace hit replacement (render v ps)))

theorem exact_check (hit : Pattern) (replacement : Text) (ps : List Part) :
    check hit ps = true ↔ Same hit replacement ps := by
  constructor
  · intro ok v
    simp [destructive, mandatory hit ps v ok]
  · intro h
    specialize h (fun _ => [])
    unfold check
    cases k : (render (fun _ => []) ps).any hit <;> simp [destructive, k] at h ⊢

def write (heap : Nat → Text) (slot : Nat) (value : Text) :=
  fun k => if k = slot then value else heap k

theorem verified {hit : Pattern} {ps : List Part} (replacement : Text)
    (ok : check hit ps = true) (v : Inputs) (heap : Nat → Text)
    (slot : Nat) (live : List Nat) (fresh : slot ∉ live) :
    let input := render v ps
    let updated := write heap slot (replace hit replacement input)
    destructive hit replacement input false = some (some (updated slot)) ∧
    updated slot = replace hit replacement input ∧
    ∀ k ∈ live, updated k = heap k := by
  dsimp only
  rw [(exact_check hit replacement ps).mp ok v]
  simp only [write, ↓reduceIte, true_and]
  intro k hk
  have ne : k ≠ slot := by intro e; exact fresh (e ▸ hk)
  simp [ne]

def ranges (negated : Bool) (spans : List (Nat × Nat)) : Pattern :=
  fun c => (spans.any fun (lo, hi) => lo ≤ c.toNat && c.toNat ≤ hi) != negated

-- Check the codepoint model independently of Ruby's verdict.
#guard destructive (ranges false [(48,57)]) [] "a12b".toList false == some (some "ab".toList)
#guard destructive (ranges false [(58,58)]) " => ".toList "a:b".toList false ==
  some (some "a => b".toList)
#guard destructive (ranges true [(97,122)]) "-".toList "a-".toList false ==
  some (some "a-".toList)
#guard destructive (ranges false [(48,57)]) [] "abc".toList false == some none
#guard destructive (ranges false [(48,57)]) [] "1".toList true == none

#print axioms exact_check
#print axioms verified
end Substitution
