/-!
Ruby 3 argument binding for a call with written arguments (no splat, no
keyword splat, no forwarding): which calls reach a method body.

`takes` is the check that `Parameters.takes?` in lib/sigfactory/parameters.rb
runs. `Binds` is the relational reading of Ruby 3's rule: the positional arguments fill every
required parameter, some optional ones, and the rest parameter if there is
one; each written keyword lands on a named keyword or a keyword rest; each
required keyword is written; a method with no keyword parameter takes the
keywords as one more positional hash.
Names are numbers, as the caller numbers the keyword names, so no String
reasoning enters the proofs.
-/

namespace ArgumentBinding

inductive Param where
  | req | opt | rest
  | key (name : Nat) | keyreq (name : Nat) | keyrest | nokey
  deriving DecidableEq, Repr

structure Shape where
  positional : Nat
  keywords : List Nat
  deriving Repr

namespace Param
def isKeyed : Param → Bool
  | key _ | keyreq _ | keyrest => true
  | _ => false
def named : Param → Option Nat
  | key n | keyreq n => some n
  | _ => none
def required : Param → Option Nat
  | keyreq n => some n
  | _ => none
end Param

def countReq (ps : List Param) : Nat := (ps.filter (· == .req)).length
def countOpt (ps : List Param) : Nat := (ps.filter (· == .opt)).length
def hasRest (ps : List Param) : Bool := ps.contains .rest
def hasKeyrest (ps : List Param) : Bool := ps.contains .keyrest
def hasNokey (ps : List Param) : Bool := ps.contains .nokey
def keyed (ps : List Param) : Bool := ps.any Param.isKeyed
def names (ps : List Param) : List Nat := ps.filterMap Param.named
def requiredKeys (ps : List Param) : List Nat := ps.filterMap Param.required

/-- The checker, as Parameters.takes? writes it. -/
def takes (ps : List Param) (c : Shape) : Bool :=
  if hasNokey ps && !decide (c.keywords = []) then false else
  let (pos, ks) := if keyed ps then (c.positional, c.keywords)
    else (c.positional + (if c.keywords = [] then 0 else 1), [])
  decide (countReq ps ≤ pos) &&
  (hasRest ps || decide (pos ≤ countReq ps + countOpt ps)) &&
  (hasKeyrest ps || ks.all (fun k => (names ps).contains k)) &&
  (requiredKeys ps).all (fun k => ks.contains k)

/-- Ruby 3's binding, read as: some split of the positional arguments
fills the slots, and every keyword has a place. -/
def Binds (ps : List Param) (c : Shape) : Prop :=
  ¬ (hasNokey ps = true ∧ c.keywords ≠ []) ∧
  ∃ pos ks, (if keyed ps then pos = c.positional ∧ ks = c.keywords
             else pos = c.positional + (if c.keywords = [] then 0 else 1) ∧ ks = []) ∧
    (∃ nOpt nRest, nOpt ≤ countOpt ps ∧ (nRest = 0 ∨ hasRest ps = true) ∧
       pos = countReq ps + nOpt + nRest) ∧
    (∀ k ∈ ks, k ∈ names ps ∨ hasKeyrest ps = true) ∧
    (∀ k ∈ requiredKeys ps, k ∈ ks)

theorem pos_fits (r o p : Nat) (rest : Bool) :
    (decide (r ≤ p) && (rest || decide (p ≤ r + o))) = true ↔
    ∃ nOpt nRest, nOpt ≤ o ∧ (nRest = 0 ∨ rest = true) ∧ p = r + nOpt + nRest := by
  constructor
  · intro h
    simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.or_eq_true] at h
    obtain ⟨h1, h2⟩ := h
    by_cases hr : rest = true
    · exact ⟨0, p - r, Nat.zero_le _, Or.inr hr, by omega⟩
    · have h2' : p ≤ r + o := by
        rcases h2 with h2 | h2
        · exact absurd h2 hr
        · exact h2
      exact ⟨p - r, 0, by omega, Or.inl rfl, by omega⟩
  · rintro ⟨nOpt, nRest, h1, h2, h3⟩
    simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.or_eq_true]
    refine ⟨by omega, ?_⟩
    rcases h2 with h2 | h2
    · exact Or.inr (by omega)
    · exact Or.inl h2

theorem takes_iff_binds (ps : List Param) (c : Shape) :
    takes ps c = true ↔ Binds ps c := by
  unfold takes Binds
  by_cases hn : (hasNokey ps && !decide (c.keywords = [])) = true
  · simp only [hn, ite_true]
    simp only [Bool.and_eq_true, Bool.not_eq_true', decide_eq_false_iff_not] at hn
    constructor
    · intro h; cases h
    · rintro ⟨h, _⟩; exact absurd ⟨hn.1, hn.2⟩ h
  · have hn' : ¬ (hasNokey ps = true ∧ c.keywords ≠ []) := by
      intro ⟨a, b⟩; apply hn; simp [a, b]
    simp only [hn, ite_false, Bool.false_eq_true]
    cases hk : keyed ps
    · simp only [Bool.false_eq_true, ite_false]
      constructor
      · intro h
        simp only [Bool.and_eq_true] at h
        obtain ⟨⟨⟨h1, h2⟩, _⟩, h4⟩ := h
        refine ⟨hn', _, [], ⟨rfl, rfl⟩, ?_, by simp, ?_⟩
        · exact (pos_fits _ _ _ _).1 (by simp only [Bool.and_eq_true]; exact ⟨h1, h2⟩)
        · intro k hk'
          have := List.all_eq_true.1 h4 k hk'
          simp at this
      · rintro ⟨_, pos, ks, ⟨hp, hks⟩, hfit, _, hreq⟩
        subst hks
        have hpos : (c.positional + if c.keywords = [] then 0 else 1) = pos := hp.symm
        simp only [Bool.and_eq_true]
        refine ⟨⟨?_, by simp⟩, ?_⟩
        · have := (pos_fits _ _ _ _).2 hfit
          simp only [Bool.and_eq_true] at this
          rw [hpos]; exact this
        · apply List.all_eq_true.2
          intro k hk'; exact absurd (hreq k hk') (by simp)
    · simp only [ite_true]
      constructor
      · intro h
        simp only [Bool.and_eq_true] at h
        obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := h
        refine ⟨hn', c.positional, c.keywords, ⟨rfl, rfl⟩,
          (pos_fits _ _ _ _).1 (by simp only [Bool.and_eq_true]; exact ⟨h1, h2⟩), ?_, ?_⟩
        · intro k hk'
          simp only [Bool.or_eq_true] at h3
          rcases h3 with h3 | h3
          · exact Or.inr h3
          · exact Or.inl (by simpa using List.all_eq_true.1 h3 k hk')
        · intro k hk'; simpa using List.all_eq_true.1 h4 k hk'
      · rintro ⟨_, pos, ks, ⟨hp, hks⟩, hfit, hkw, hreq⟩
        subst hp hks
        have := (pos_fits _ _ _ _).2 hfit
        simp only [Bool.and_eq_true] at this ⊢
        refine ⟨⟨this, ?_⟩, ?_⟩
        · by_cases hr : hasKeyrest ps = true
          · simp [hr]
          · simp only [Bool.or_eq_true]
            right
            apply List.all_eq_true.2
            intro k hk'
            rcases hkw k hk' with h | h
            · simpa using h
            · exact absurd h hr
        · apply List.all_eq_true.2
          intro k hk'; simpa using hreq k hk'

/-- A call step, from the point where the arguments have been evaluated:
Ruby evaluates them (with any side effect) before it binds, so `s` is the
state after that evaluation. A call that does not bind raises before the
body runs, so the body changes nothing. Only this negative direction is
used to prune callers; a splat, a keyword splat, or forwarding is not a
`Shape` and stays a caller that may bind. -/
inductive Outcome (σ : Type) where
  | ran (s : σ)
  | argumentError (s : σ)

def callStep {σ : Type} (ps : List Param) (c : Shape) (body : σ → σ) (s : σ) : Outcome σ :=
  if takes ps c then .ran (body s) else .argumentError s

theorem unbound_call_runs_nothing {σ : Type} (ps : List Param) (c : Shape) (body : σ → σ) (s : σ)
    (h : ¬ Binds ps c) : callStep ps c body s = .argumentError s := by
  unfold callStep
  have : takes ps c = false := by
    cases e : takes ps c
    · rfl
    · exact absurd ((takes_iff_binds ps c).1 e) h
  simp [this]


end ArgumentBinding
