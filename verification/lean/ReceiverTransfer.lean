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
