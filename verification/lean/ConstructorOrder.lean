namespace Sigfactory.ConstructorOrder

-- One tracked field, total silent assignment, fixed parent dispatch.
-- A parent can write, log and publish self before raising.
structure Result where
  exit : Option Nat
  field : Nat
  events : List Nat
  escaped : Bool
  deriving DecidableEq

def after (value : Nat) (p : Result) : Result :=
  match p.exit with
  | none => p
  | some _ => {p with exit := some value, field := value}

-- Ordinary Class#new discards initialize's return. The caller sees
-- the field on success or when the object escaped during failure.
def observe (p : Result) :=
  (p.exit.isSome, p.events, p.escaped,
   if p.exit.isSome || p.escaped then some p.field else none)

def unchanged (value : Nat) (pre post : Result) : Prop :=
  pre.events = post.events ∧ pre.escaped = post.escaped ∧
  match pre.exit, post.exit with
  | some _, some _ => pre.field = value
  | none, none => pre.escaped = true → pre.field = post.field
  | _, _ => False

theorem exact (parent : Nat → Result) (initial value : Nat) :
    observe (parent value) = observe (after value (parent initial)) ↔
      unchanged value (parent value) (parent initial) := by
  generalize parent value = a
  generalize parent initial = b
  obtain ⟨x,f,t,e⟩ := a
  obtain ⟨y,g,u,d⟩ := b
  cases x <;> cases y <;> cases e <;> cases d <;>
    simp [observe, after, unchanged]

-- No reads or writes of the field and no escape on failure.
theorem framed (exit : Option Nat) (events : List Nat) (initial value : Nat) :
    observe ⟨exit,value,events,false⟩ =
      observe (after value ⟨exit,initial,events,false⟩) := by
  cases exit <;> rfl

theorem leaked (events : List Nat) (initial value : Nat) :
    observe ⟨none,value,events,true⟩ =
      observe (after value ⟨none,initial,events,true⟩) ↔ value = initial := by
  simp [observe,after]

#print axioms exact
#print axioms framed
#print axioms leaked
end Sigfactory.ConstructorOrder
