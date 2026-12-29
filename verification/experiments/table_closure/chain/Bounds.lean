import CoreRuby

/- The value at a slot is justified by a finite path, not by selecting a
self-supporting solution. Edges represent identity of the transported value.
Expression evaluation that creates a value must be an explicit root. -/
open Sigfactory.CoreRuby
namespace Chain.Bounds

variable {Slot Name : Type}
structure Flow (Slot Name : Type) where
  edge : Slot → Slot → Prop
  literal : Slot → Val → Prop
  decision : Slot → Val → Prop
  premise : Name → Slot → Val → Prop

inductive Path (g : Flow Slot Name) : Slot → Val → List Slot → List Name → Prop where
  | literal {x v} : g.literal x v → Path g x v [] []
  | decision {x v} : g.decision x v → Path g x v [x] []
  | premise {x v n} : g.premise n x v → Path g x v [] [n]
  | move {x y v ds ns} : g.edge x y → Path g x v ds ns → Path g y v ds ns

def Closed (g : Flow Slot Name) (ok : Slot → Val → Prop) :=
  (∀ x v, g.literal x v → ok x v) ∧
  (∀ x y v, g.edge x y → ok x v → ok y v)

def Supports (g : Flow Slot Name) (ok : Slot → Val → Prop)
    (ds : List Slot) (ns : List Name) :=
  (∀ x ∈ ds, ∀ v, g.decision x v → ok x v) ∧
  (∀ n ∈ ns, ∀ x v, g.premise n x v → ok x v)

theorem sound {g : Flow Slot Name} {ok : Slot → Val → Prop} (closed : Closed g ok)
    {x v ds ns} (route : Path g x v ds ns) (trusted : Supports g ok ds ns) : ok x v := by
  induction route with
  | literal h => exact closed.1 _ _ h
  | decision h => exact trusted.1 _ (by simp) _ h
  | premise h => exact trusted.2 _ (by simp) _ _ h
  | move step _ ih => exact closed.2 _ _ _ step (ih trusted)

-- Each event in the execution, including intermediate stores and initial
-- nil, has to be covered by the translation boundary.
theorem execution {g : Flow Slot Name} {ok : Slot → Val → Prop}
    (closed : Closed g ok) (events : List (Slot × Val))
    (covers : ∀ e ∈ events, ∃ ds ns, Path g e.1 e.2 ds ns ∧ Supports g ok ds ns) :
    ∀ e ∈ events, ok e.1 e.2 := by
  intro e member
  obtain ⟨_, _, route, support⟩ := covers e member
  exact sound closed route support

theorem independent {g : Flow Slot Name} {ok : Slot → Val → Prop} (closed : Closed g ok)
    {x v} (route : Path g x v [] []) : ok x v :=
  sound closed route (by simp [Supports])

def Reachable (g : Flow Slot Name) (x : Slot) (v : Val) :=
  ∃ ds ns, Path g x v ds ns

def Step (g : Flow Slot Name) (r : Slot → Val → Prop) (x : Slot) (v : Val) :=
  g.literal x v ∨ g.decision x v ∨ (∃ n, g.premise n x v) ∨
    ∃ y, g.edge y x ∧ r y v

theorem fixed (g : Flow Slot Name) (x : Slot) (v : Val) :
    Reachable g x v ↔ Step g (Reachable g) x v := by
  constructor
  · rintro ⟨ds, ns, h⟩
    cases h with
    | literal a => exact .inl a
    | decision a => exact .inr (.inl a)
    | premise a => exact .inr (.inr (.inl ⟨_, a⟩))
    | move e p => exact .inr (.inr (.inr ⟨_, e, _, _, p⟩))
  · rintro (a | a | ⟨_, a⟩ | ⟨_, e, _, _, p⟩)
    · exact ⟨_, _, .literal a⟩
    · exact ⟨_, _, .decision a⟩
    · exact ⟨_, _, .premise a⟩
    · exact ⟨_, _, .move e p⟩

theorem least {g : Flow Slot Name} {r : Slot → Val → Prop}
    (h : ∀ x v, Step g r x v → r x v) {x v} (p : Reachable g x v) : r x v := by
  obtain ⟨_, _, route⟩ := p
  induction route with
  | literal a => exact h _ _ (.inl a)
  | decision a => exact h _ _ (.inr (.inl a))
  | premise a => exact h _ _ (.inr (.inr (.inl ⟨_, a⟩)))
  | move e _ ih => exact h _ _ (.inr (.inr (.inr ⟨_, e, ih⟩)))

def loopOnly : Flow Unit Unit :=
  ⟨fun _ _ => True, fun _ _ => False, fun _ _ => False, fun _ _ _ => False⟩

theorem ambiguous (b : Prop) (v : Val) :
    Step loopOnly (fun _ _ => b) () v ↔ b := by simp [Step, loopOnly]

theorem unsupported (v : Val) : ¬ Reachable loopOnly () v := by
  intro p
  exact least (r := fun _ _ => False) (fun _ w => (ambiguous False w).mp) p

#print axioms fixed
#print axioms least
#print axioms unsupported
namespace Shop
inductive Key where | arg | field | result deriving DecidableEq
open Key

def model : Flow Key String where
  edge x y := (x = arg ∧ y = field) ∨ (x = field ∧ y = result) ∨ (x = result ∧ y = field)
  literal x v := x = field ∧ v = .nil
  decision x v := x = arg ∧ v = .str "tea"
  premise n x v := n = "restock" ∧ x = field ∧ v = .str "coffee"

def fits (_ : Key) (v : Val) := v = .nil ∨ v.hasTy .str

theorem stable : Closed model fits := by
  constructor
  · intro x v h
    exact .inl h.2
  · intro x y v _ h
    exact h

theorem initial : Path model field .nil [] [] := .literal ⟨rfl, rfl⟩
theorem first : Path model field (.str "tea") [arg] [] :=
  .move (.inl ⟨rfl, rfl⟩) (.decision ⟨rfl, rfl⟩)
theorem again : Path model field (.str "tea") [arg] [] :=
  .move (.inr (.inr ⟨rfl, rfl⟩)) (.move (.inr (.inl ⟨rfl,rfl⟩)) first)
theorem last : Path model result (.str "coffee") [] ["restock"] :=
  .move (.inr (.inl ⟨rfl,rfl⟩)) (.premise ⟨rfl, rfl, rfl⟩)

theorem trace :
    ∀ e ∈ ([(field, Val.nil), (field, .str "tea"), (result, .str "coffee")]),
      fits e.1 e.2 := by
  apply execution stable
  intro e h
  simp only [List.mem_cons, List.not_mem_nil, or_false] at h
  rcases h with rfl | rfl | rfl
  · exact ⟨_, _, initial, by simp [Supports]⟩
  · exact ⟨_, _, again, by simp [Supports, model, fits, Val.hasTy]⟩
  · exact ⟨_, _, last, by simp [Supports, model, fits, Val.hasTy]⟩

end Shop
#print axioms sound
#print axioms execution
#print axioms Shop.trace
end Chain.Bounds
