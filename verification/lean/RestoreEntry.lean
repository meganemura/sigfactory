import NewBinding

namespace Sigfactory.RestoreEntry

-- Project one resolved initializer parameter and one object field.
-- Restore is a state observation, never a summary of all loader effects.
inductive Event where
  | entry (arg : Nat)
  | restore (field : Nat)
  | write (field : Nat)

def args : List Event → List Nat
  | [] => []
  | .entry a :: xs => a :: args xs
  | _ :: xs => args xs

def fields : List Event → List Nat
  | [] => []
  | .entry _ :: xs => fields xs
  | .restore v :: xs | .write v :: xs => v :: fields xs

theorem excludeExact (visible : List Nat) (effects : List Event) :
    (∀ allowed : Nat → Prop, (∀ a ∈ visible, allowed a) →
      ∀ a ∈ args effects, allowed a) ↔ args effects ⊆ visible := by
  constructor
  · intro h
    exact fun _ ha => h (· ∈ visible) (by simp) _ ha
  · exact fun sub allowed typed a ha => typed a (sub ha)

theorem bypassOnly (effects : List Event) :
    (∀ allowed : Nat → Prop, ∀ a ∈ args effects, allowed a) ↔ args effects = [] := by
  constructor
  · intro h
    cases eq : args effects with
    | nil => rfl
    | cons a xs => exact False.elim (h (fun _ => False) a (by simp [eq]))
  · intro eq
    simp [eq]

theorem independent (a b : Nat) (h : a ≠ b) :
    let t := [Event.entry a, .write a, .restore b]
    args t ⊆ [a] ∧ ¬ fields t ⊆ [a] := by
  simp [args, fields, Ne.symm h]

#print axioms excludeExact
#print axioms bypassOnly
#print axioms independent

open NewBinding

-- The inventory covers every actual entry not accounted for in effects,
-- including later calls whose arguments depend on restored state.
theorem combined (ordinary : Bool) (s : Shape) (k : Keywords)
    (sites : List Site) (enters : Site → Prop)
    (inventory : ∀ c, enters c → c ∈ sites)
    (entry : ∀ c, ordinary = true → c.spread = false → enters c → Binds s k c.count c.keys)
    (values : Site → List Nat) (effects : List Event)
    (allowed : Nat → Prop)
    (typed : ∀ c ∈ candidates ordinary s k sites, ∀ v ∈ values c, allowed v)
    (extra : ∀ v ∈ args effects, allowed v)
    (v : Nat) (actual : v ∈ args effects ∨ ∃ c, enters c ∧ v ∈ values c) :
    allowed v := by
  rcases actual with h | ⟨c,h,hv⟩
  · exact extra v h
  · exact typed c (covers ordinary s k sites enters inventory entry c h) v hv

#print axioms combined
end Sigfactory.RestoreEntry
