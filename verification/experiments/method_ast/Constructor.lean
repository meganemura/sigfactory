import Dependent

namespace Constructor
open Dependent

inductive Tag where
  | str | int | bool | nil
  deriving DecidableEq

-- The projection accepts nonempty unions of the four supported tags.
structure Ty where
  first : Tag
  rest : List Tag

def Ty.tags (t : Ty) := t.first :: t.rest

structure Contract where
  x : Ty  -- required child argument
  y : Ty  -- optional child argument
  a : Ty  -- first required parent argument
  b : Ty  -- second required parent argument

-- Token zero is nil. Every other value has a stable runtime tag.
def tag (classify : Nat → Tag) : Nat → Tag
  | 0 => .nil
  | n+1 => classify n

def allowed (c : Contract) (kind : Nat → Tag) (x : Nat) (y : Option Nat) : Prop :=
  kind x ∈ c.x.tags ∧ ∀ v, y = some v → kind v ∈ c.y.tags

def acceptsParent (c : Contract) (kind : Nat → Tag) (packet : Option Defaults.Args) : Prop :=
  ∃ a b, packet = some ⟨[a,b], []⟩ ∧ kind a ∈ c.a.tags ∧ kind b ∈ c.b.tags

def send (x : Nat) (y : Option Nat) :=
  sendBound 2 [] .bare (indexed [] [] (compile [] init) [some x, y])

def Safe (c : Contract) : Prop :=
  ∀ classify x y, allowed c (tag classify) x y →
    acceptsParent c (tag classify) (send x y)

def subset (s t : Ty) : Bool := s.tags.all (fun k => t.tags.contains k)

theorem subset_iff (s t : Ty) :
    subset s t = true ↔ ∀ k ∈ s.tags, k ∈ t.tags := by
  simp [subset, List.all_eq_true]

def check (c : Contract) := subset c.x c.a && subset c.x c.b && subset c.y c.b

theorem sound {c : Contract} (ok : check c = true) : Safe c := by
  simp only [check, Bool.and_eq_true, subset_iff] at ok
  intro classify x y input
  cases y with
  | none =>
    exact ⟨x, x, (omitted x).2, ok.1.1 _ input.1, ok.1.2 _ input.1⟩
  | some v =>
    exact ⟨x, v, (supplied x v).2, ok.1.1 _ input.1, ok.2 _ (input.2 v rfl)⟩

theorem complete {c : Contract} (safe : Safe c) : check c = true := by
  have both : ∀ k ∈ c.x.tags, k ∈ c.a.tags ∧ k ∈ c.b.tags := by
    intro k hk
    obtain ⟨a,b,packet,ha,hb⟩ := safe (fun _ => k) 1 none ⟨hk, by simp⟩
    unfold send at packet
    rw [(omitted 1).2] at packet
    cases packet
    exact ⟨ha,hb⟩
  simp only [check, Bool.and_eq_true, subset_iff]
  refine ⟨⟨fun k h => (both k h).1, fun k h => (both k h).2⟩, ?_⟩
  intro k hk
  let classify : Nat → Tag := fun n => if n = 0 then c.x.first else k
  have input : allowed c (tag classify) 1 (some 2) := by
    exact ⟨List.mem_cons_self, by intro v h; cases h; exact hk⟩
  obtain ⟨a,b,packet,_,hb⟩ := safe classify 1 (some 2) input
  unfold send at packet
  rw [(supplied 1 2).2] at packet
  cases packet
  exact hb

theorem check_iff (c : Contract) : check c = true ↔ Safe c := ⟨sound, complete⟩

-- The result also applies before lowering named parameter references.
theorem source_safe {c : Contract} (ok : check c = true) (classify : Nat → Tag)
    (x : Nat) (y : Option Nat) (input : allowed c (tag classify) x y) :
    acceptsParent c (tag classify)
      (sendBound 2 [] .bare (named [] [] init [some x,y])) := by
  rw [← forwarding_preserved]
  exact sound ok classify x y input

#print axioms check_iff
#print axioms source_safe
end Constructor
