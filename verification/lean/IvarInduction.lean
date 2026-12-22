import RecordClosure

namespace Sigfactory.IvarInduction
open RecordClosure

-- Atoms encode (receiver region, slot, possible value tag). Every initial
-- value, including Ruby's implicit nil, requires a zero-premise rule.
def Closed (g : List Rule) (p : Nat → Prop) :=
  ∀ r ∈ g, (∀ d ∈ r.2, p d) → p r.1

theorem solution (g : List Rule) :
    Closed g (fun a => a ∈ solve g) ∧
    ∀ p, Closed g p → ∀ a ∈ solve g, p a := by
  constructor
  · intro r mem deps
    exact (least g _).mpr (.intro r mem (fun d hd => (least g d).mp (deps d hd)))
  · exact transfer g

-- A step can kill arbitrary old facts. Each newly observable fact needs
-- a transition rule supported by the pre-state, including alias effects.
variable {S : Type} (facts : S → Nat → Prop)
def Covered (g : List Rule) (s t : S) :=
  ∀ a, facts t a → facts s a ∨
    ∃ r ∈ g, r.1 = a ∧ ∀ d ∈ r.2, facts s d

theorem inductiveStep (g : List Rule) (s t : S)
    (cover : Covered facts g s t)
    (inv : ∀ a, facts s a → a ∈ solve g) :
    ∀ a, facts t a → a ∈ solve g := by
  intro a ha
  rcases cover a ha with old | ⟨r, mem, rfl, deps⟩
  · exact inv a old
  · exact (solution g).1 r mem (fun d hd => inv d (deps d hd))

inductive Reach (init : S → Prop) (step : S → S → Prop) : S → Prop where
  | start (s) (h : init s) : Reach init step s
  | next (s t) (prev : Reach init step s) (edge : step s t) : Reach init step t

theorem invariant (g : List Rule) (init : S → Prop) (step : S → S → Prop)
    (seed : ∀ s, init s → ∀ a, facts s a → (a, []) ∈ g)
    (writes : ∀ s t, step s t → Covered facts g s t)
    (s : S) (reachable : Reach init step s) :
    ∀ a, facts s a → a ∈ solve g := by
  induction reachable with
  | start s h =>
    intro a ha
    exact (solution g).1 (a, []) (seed s h a ha) (by simp)
  | next s t _ edge ih => exact inductiveStep facts g s t (writes s t edge) ih

-- 0..3 = first slot nil/saved/possibly unsaved/unknown, 4..7 = second.
-- Dup retains nil but can lose persistence. A plain copy propagates it.
def cycle : List Rule :=
  [(0, []), (4, []), (1, []), (5, []), (4, [0]), (6, [1]), (6, [2]),
   (0, [4]), (1, [5]), (2, [6]), (7, [3]), (3, [7])]

#guard (solve cycle).mergeSort == [0, 1, 2, 4, 5, 6]
#guard 3 ∈ solve ((7, []) :: cycle)
#guard 7 ∉ solve cycle
#print axioms solution
#print axioms invariant
end Sigfactory.IvarInduction
