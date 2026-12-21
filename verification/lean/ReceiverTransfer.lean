namespace Sigfactory.ReceiverTransfer

-- A key identifies an object at a revision of all relevant dependencies.
-- Each step overapproximates possible normal results, including aliases.
variable {K : Type}

def Safe (fact : K → Prop) (step : K → K → Prop) : Prop :=
  ∀ x y, fact x → step x y → fact y

theorem exact (step : K → K → Prop) :
    (∀ fact, Safe fact step) ↔ ∀ x y, step x y → x = y := by
  constructor
  · intro h x y edge
    exact h (fun z => x = z) x y rfl edge
  · intro h fact x y hx edge
    exact h x y edge ▸ hx

def chain (a b : K → K → Prop) (x z : K) : Prop :=
  ∃ y, a x y ∧ b y z

theorem compose {p : K → Prop} {a b : K → K → Prop}
    (ha : Safe p a) (hb : Safe p b) : Safe p (chain a b) := by
  rintro x z hx ⟨y, xy, yz⟩
  exact hb y z (ha x y hx xy) yz

-- A distinct receiver may inherit a specific capability via independent
-- evidence that its observation refines the original one.
theorem transfer {A : Type} (obs : K → A → Prop) (step : K → K → Prop) :
    (∀ allowed : A → Prop, Safe (fun k => ∀ a, obs k a → allowed a) step) ↔
    ∀ x y, step x y → ∀ a, obs y a → obs x a := by
  constructor
  · intro h x y edge
    exact h (obs x) x y (fun _ hx => hx) edge
  · intro h allowed x y hx edge a hy
    exact hx a (h x y edge a hy)

-- Same nominal class, different lookup result. Include absence explicitly
-- so the empty receiver cannot satisfy a return-only test vacuously.
inductive Lookup where
  | missing | string

def lookup (boot : Bool) (out : Lookup) : Prop :=
  out = (if boot then .string else .missing)

example : ¬ Safe (fun k => ∀ a, lookup k a → a = .string)
    (fun _ y => y = false) := by
  intro h
  have bad := h true false (fun _ hx => hx) rfl .missing rfl
  contradiction

#print axioms exact
#print axioms compose
#print axioms transfer
end Sigfactory.ReceiverTransfer

namespace Sigfactory.ReceiverTransfer
variable {K A : Type}

theorem nonempty {obs : K → A → Prop} {step : K → K → Prop}
    (total : ∀ k, ∃ a, obs k a) (x y : K) (edge : step x y)
    (h : ∀ allowed : A → Prop, Safe (fun k => ∀ a, obs k a → allowed a) step)
    (v : A) (only : ∀ a, obs x a → a = v) : obs y v := by
  obtain ⟨a, ha⟩ := total y
  have eq := only a ((transfer obs step).mp h x y edge a ha)
  exact eq ▸ ha

#print axioms nonempty
end Sigfactory.ReceiverTransfer

namespace Sigfactory.ReceiverTransfer
variable {K A Key : Type}

-- A cache may reuse a universal observation guarantee in either direction
-- exactly when equal keys cannot hide a difference in possible outcomes.
theorem keyExact (obs : K → A → Prop) (key : K → Key) :
    (∀ allowed : A → Prop, Safe (fun k => ∀ a, obs k a → allowed a)
      (fun x y => key x = key y)) ↔
    ∀ x y, key x = key y → ∀ a, obs x a ↔ obs y a := by
  rw [transfer]
  constructor
  · intro h x y e a
    exact ⟨h y x e.symm a, h x y e a⟩
  · intro h x y e a
    exact (h x y e a).mpr

-- A shallow copy may share table and lookup evidence at one revision.
-- The table alone cannot distinguish a lexical or singleton override.
structure Snapshot where
  table : Nat
  revision : Nat
  dispatch : Nat
  receiver : Nat

def evidence (s : Snapshot) := (s.table, s.revision, s.dispatch)

theorem copyLookup (resolve : Nat × Nat × Nat → A → Prop) (allowed : A → Prop) :
    Safe (fun s => ∀ a, resolve (evidence s) a → allowed a)
      (fun x y => evidence x = evidence y) := by
  apply (keyExact (fun s => resolve (evidence s)) evidence).mpr _ allowed
  intro x y h a
  rw [h]

example : ¬ (∀ allowed : Nat → Prop,
    Safe (fun s : Snapshot => ∀ a, s.dispatch = a → allowed a)
      (fun x y => (x.table, x.revision) = (y.table, y.revision))) := by
  intro h
  have bad := h (fun a => a = 0) ⟨0,0,0,0⟩ ⟨0,0,1,0⟩
    (fun _ e => e.symm) rfl 1 rfl
  contradiction

#print axioms keyExact
#print axioms copyLookup
end Sigfactory.ReceiverTransfer

namespace Sigfactory.ReceiverTransfer
variable {K Key A : Type}

def reuse [DecidableEq Key] (old new : Option Key) : Bool :=
  match old, new with
  | some a, some b => decide (a = b)
  | _, _ => false

-- Unknown keys must never collide. Only populated buckets require a
-- semantic invariant, so unrelated unknown states can disagree.
theorem reuseExact [DecidableEq Key] (obs : K → A → Prop) (key : K → Option Key) :
    (∀ allowed : A → Prop, Safe (fun k => ∀ a, obs k a → allowed a)
      (fun x y => reuse (key x) (key y) = true)) ↔
    ∀ x y v, key x = some v → key y = some v → ∀ a, obs x a ↔ obs y a := by
  rw [transfer]
  constructor
  · intro h x y v hx hy a
    exact ⟨h y x (by simp [hx, hy, reuse]) a, h x y (by simp [hx, hy, reuse]) a⟩
  · intro h x y edge a
    cases hx : key x <;> cases hy : key y <;> simp [hx, hy, reuse] at edge
    subst_vars
    exact (h x y _ hx hy a).mpr

#guard !reuse (none : Option Nat) none
#guard !reuse (some 1) none
#guard !reuse none (some 1)
#guard !reuse (some 1) (some 2)
#guard reuse (some 1) (some 1)
#print axioms reuseExact
end Sigfactory.ReceiverTransfer
