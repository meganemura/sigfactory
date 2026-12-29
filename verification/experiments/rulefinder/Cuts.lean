-- An independent flag contributes one of its two possible regions.
variable {R : Type}
abbrev Zone (R : Type) := R → Bool

def mark (s : Zone R) (x : R) : Int := if s x then 1 else 0
def both (s : Zone R) (p : R × R) : Int := if s p.1 && s p.2 then 1 else 0
def forced (es : List (R × R)) (s : Zone R) : Int := (es.map (both s)).sum
def countIn (xs : List R) (s : Zone R) : Int := (xs.map (mark s)).sum

def meetZ (s t : Zone R) : Zone R := fun x => s x && t x
def joinZ (s t : Zone R) : Zone R := fun x => s x || t x

def modular (d : Zone R → Int) :=
  ∀ s t, d s + d t = d (meetZ s t) + d (joinZ s t)
def fits (es : List (R × R)) (d : Zone R → Int) :=
  ∀ s, forced es s ≤ d s

theorem mark_mod (x : R) : modular (fun s => mark s x) := by
  intro s t
  unfold mark meetZ joinZ
  dsimp only
  by_cases h : s x = true <;> by_cases k : t x = true <;> simp [h, k]

theorem forced_pair (e : R × R) (s t : Zone R) :
    both s e + both t e ≤ both (meetZ s t) e + both (joinZ s t) e := by
  unfold both meetZ joinZ
  cases s e.1 <;> cases t e.1 <;> cases s e.2 <;> cases t e.2 <;> decide

theorem forced_merge (es : List (R × R)) (s t : Zone R) :
    forced es s + forced es t ≤ forced es (meetZ s t) + forced es (joinZ s t) := by
  induction es with
  | nil => simp [forced]
  | cons e es ih =>
    have := forced_pair e s t
    simp only [forced, List.map_cons, List.sum_cons] at *
    omega

def debit (d : Zone R → Int) (x : R) := fun s => d s - mark s x

theorem choose (a b : R) (es : List (R × R)) (d : Zone R → Int)
    (hm : modular d) (ok : fits ((a,b) :: es) d) :
    fits es (debit d a) ∨ fits es (debit d b) := by
  have step (s : Zone R) : both s (a,b) + forced es s ≤ d s := by
    simpa [forced] using ok s
  by_cases ha : fits es (debit d a)
  · exact .inl ha
  right
  unfold fits at ha
  obtain ⟨s, hs⟩ := Classical.not_forall.mp ha
  intro t
  have sa : s a = true := by
    have := step s
    unfold debit mark at hs
    unfold both at this
    simp only at this
    cases h : s a <;> simp [h] at * <;> omega
  have h1 := step (meetZ s t)
  have h2 := step (joinZ s t)
  have h3 := forced_merge es s t
  have h4 := hm s t
  have h5 := step t
  unfold debit mark at hs ⊢
  have h6 : 0 ≤ both (meetZ s t) (a,b) := by unfold both; split <;> decide
  have h7 : 0 ≤ both t (a,b) := by unfold both; split <;> decide
  cases tb : t b
  · simp; omega
  · have h8 : both (joinZ s t) (a,b) = 1 := by simp [both, joinZ, sa, tb]
    simp [sa] at hs
    simp
    omega

def picks : List (R × R) → List R → Prop
  | [], xs => xs = []
  | (a,b) :: es, xs => ∃ x ys, (x = a ∨ x = b) ∧ picks es ys ∧ xs = x :: ys

def balanced (d : Zone R → Int) (n : Nat) :=
  ∀ s, d s + d (fun x => !(s x)) = n

theorem construct (es : List (R × R)) (d : Zone R → Int)
    (hm : modular d) (hb : balanced d es.length) (ok : fits es d) :
    ∃ xs, picks es xs ∧ ∀ s, countIn xs s = d s := by
  induction es generalizing d with
  | nil =>
    refine ⟨[], rfl, ?_⟩
    intro s
    have h := hb s
    have h1 := ok s
    have h2 := ok (fun x => !(s x))
    simp [forced, countIn] at *
    omega
  | cons e es ih =>
    obtain ⟨a,b⟩ := e
    have pick : ∃ x, (x = a ∨ x = b) ∧ fits es (debit d x) := by
      rcases choose a b es d hm ok with ha | hb'
      · exact ⟨a, .inl rfl, ha⟩
      · exact ⟨b, .inr rfl, hb'⟩
    obtain ⟨x, hx, fit⟩ := pick
    have m : modular (debit d x) := by
      intro s t
      have h := hm s t
      have h' := mark_mod x s t
      dsimp only at h'
      unfold debit
      omega
    have b' : balanced (debit d x) es.length := by
      intro s
      have h := hb s
      unfold debit mark
      cases e : s x <;> simp [e] at * <;> omega
    obtain ⟨ys, ps, eq⟩ := ih _ m b' fit
    refine ⟨x :: ys, ⟨x, ys, hx, ps, rfl⟩, ?_⟩
    intro s
    have h := eq s
    simp only [countIn, List.map_cons, List.sum_cons, debit] at *
    omega

theorem necessary (es : List (R × R)) (xs : List R) (ps : picks es xs) (s : Zone R) :
    forced es s ≤ countIn xs s := by
  induction es generalizing xs with
  | nil => simp [forced, countIn, show xs = [] from ps]
  | cons e es ih =>
    obtain ⟨a,b⟩ := e
    obtain ⟨x, ys, hx, hy, rfl⟩ := ps
    have h := ih ys hy
    have h' : both s (a,b) ≤ mark s x := by
      rcases hx with rfl | rfl <;> simp [both, mark] <;> split <;> split <;> grind
    simp only [forced, countIn, List.map_cons, List.sum_cons] at *
    omega

theorem exact_cuts (es : List (R × R)) (target : List R) (h : target.length = es.length) :
    fits es (countIn target) ↔ ∃ xs, picks es xs ∧ ∀ s, countIn xs s = countIn target s := by
  constructor
  · intro ok
    apply construct es _ _ _ ok
    · clear h ok
      intro s t
      induction target with
      | nil => simp [countIn]
      | cons x xs ih =>
        have m := mark_mod x s t
        dsimp only at m
        simp only [countIn, List.map_cons, List.sum_cons] at *
        omega
    · rw [← h]
      clear h ok
      intro s
      induction target with
      | nil => simp [countIn]
      | cons x xs ih =>
        have m : mark s x + mark (fun y => !(s y)) x = 1 := by
          unfold mark
          cases e : s x <;> simp [e]
        simp only [countIn, List.map_cons, List.sum_cons, List.length_cons] at *
        omega
  · rintro ⟨xs, ps, eq⟩ s
    rw [← eq]
    exact necessary es xs ps s

#print axioms exact_cuts
