/-
Where the value that a read of an instance variable meets comes from.

`ShownEffects` closes the writes of a variable: a write needs its object and
its key. A read can also meet a value that no write made. The variable was
never written on that object, or the object came with it. This file names the
ways an object of a class comes to be and the ways its variable changes, and
proves what a rule may say of a read once it has shown which of them happen.

One theorem carries both types a rule writes. For a type that allows nil only
the values count: what is written, and what a loader brings. For a type with
no nil every birth counts too, since an object that `initialize` did not fill
holds nothing.

Outside the model: which Ruby each event stands for. `alloc` is `allocate`,
and every method of an ancestor written outside the texts that builds an
object of the receiver's class without `new`, as `Time.at` does for a
subclass of Time. `revive` is a loader that builds the object from data, which
names the class and the variable. `born_objects_test.rb` holds the events to
Ruby.
-/
import HeldObjects

namespace Sigfactory.BornObjects

/-- What a read of the variable on one object can meet. -/
inductive Slot where
  /-- No such object yet. -/
  | absent
  /-- In `initialize`, before its write: no other code has the object. -/
  | hidden
  /-- Other code can read it. `none` is a variable that is not set. -/
  | seen (value : Option Nat)
  deriving DecidableEq, Repr

/-- What can happen to the variable of the objects of one class. -/
inductive Event where
  /-- `new` makes the object and enters `initialize`. -/
  | new (o : Nat)
  /-- The write `initialize` makes before any other code has the object. -/
  | init (o v : Nat)
  /-- `initialize` hands the object on, ends, or raises before its write. -/
  | escape (o : Nat)
  /-- A write on an object that other code has. -/
  | write (o v : Nat)
  /-- `dup` or `clone`: a new object with what the old one holds. -/
  | copy (o old : Nat)
  /-- An object that no `initialize` ran for. -/
  | alloc (o : Nat)
  /-- A loader builds the object from data. -/
  | revive (o : Nat) (value : Option Nat)
  /-- `remove_instance_variable`. -/
  | unset (o : Nat)
  deriving DecidableEq, Repr

abbrev State := Nat → Slot

def State.put (s : State) (o : Nat) (slot : Slot) : State :=
  fun p => if p = o then slot else s p

/-- One event. An event that cannot happen in the state changes nothing. -/
def step (s : State) : Event → State
  | .new o => if s o = .absent then s.put o .hidden else s
  | .init o v => if s o = .hidden then s.put o (.seen (some v)) else s
  | .escape o => if s o = .hidden then s.put o (.seen none) else s
  | .write o v =>
    match s o with
    | .seen _ => s.put o (.seen (some v))
    | _ => s
  | .copy o old =>
    match s o, s old with
    | .absent, .seen w => s.put o (.seen w)
    | _, _ => s
  | .alloc o => if s o = .absent then s.put o (.seen none) else s
  | .revive o w => if s o = .absent then s.put o (.seen w) else s
  | .unset o =>
    match s o with
    | .seen _ => s.put o (.seen none)
    | _ => s

def run (events : List Event) : State := events.foldl step (fun _ => .absent)

/-- A slot is fine when what other code can read of it is as `P` says. -/
def Fine (P : Option Nat → Prop) : Slot → Prop
  | .seen w => P w
  | _ => True

/-- An event keeps `P` when the value it leaves for other code is as `P`
says. A copy leaves what the old object holds, so it asks nothing. -/
def Keeps (P : Option Nat → Prop) : Event → Prop
  | .new _ => True
  | .init _ v => P (some v)
  | .escape _ => P none
  | .write _ v => P (some v)
  | .copy _ _ => True
  | .alloc _ => P none
  | .revive _ w => P w
  | .unset _ => P none

theorem put_fine {P : Option Nat → Prop} {s : State} {o : Nat} {slot : Slot}
    (good : ∀ p, Fine P (s p)) (fine : Fine P slot) : ∀ p, Fine P (s.put o slot p) := by
  intro p
  unfold State.put
  split
  · exact fine
  · exact good p

theorem step_fine {P : Option Nat → Prop} {s : State} {e : Event}
    (good : ∀ p, Fine P (s p)) (keeps : Keeps P e) : ∀ p, Fine P (step s e p) := by
  cases e with
  | new o =>
    simp only [step]
    split
    · exact put_fine good trivial
    · exact good
  | init o v =>
    simp only [step]
    split
    · exact put_fine good keeps
    · exact good
  | escape o =>
    simp only [step]
    split
    · exact put_fine good keeps
    · exact good
  | write o v =>
    simp only [step]
    cases held : s o with
    | seen w => exact put_fine good keeps
    | absent => exact good
    | hidden => exact good
  | copy o old =>
    simp only [step]
    cases free : s o with
    | absent =>
      cases held : s old with
      | seen w =>
        have fine := good old
        rw [held] at fine
        exact put_fine good fine
      | absent => exact good
      | hidden => exact good
    | hidden => exact good
    | seen w => exact good
  | alloc o =>
    simp only [step]
    split
    · exact put_fine good keeps
    · exact good
  | revive o w =>
    simp only [step]
    split
    · exact put_fine good keeps
    · exact good
  | unset o =>
    simp only [step]
    cases held : s o with
    | seen w => exact put_fine good keeps
    | absent => exact good
    | hidden => exact good

theorem steps_fine {P : Option Nat → Prop} (events : List Event) :
    ∀ s : State, (∀ p, Fine P (s p)) → (∀ e ∈ events, Keeps P e) →
      ∀ p, Fine P (events.foldl step s p) := by
  induction events with
  | nil => intro s good _; exact good
  | cons e rest ih =>
    intro s good keeps
    exact ih (step s e) (step_fine good (keeps e (List.mem_cons_self ..)))
      (fun e' mem => keeps e' (List.mem_cons_of_mem _ mem))

/-- Where every event keeps `P`, every object other code can read holds a
value as `P` says. -/
theorem kept {P : Option Nat → Prop} {events : List Event}
    (keeps : ∀ e ∈ events, Keeps P e) : ∀ o, Fine P (run events o) :=
  steps_fine events _ (fun _ => trivial) keeps

/-- A value of the type, or nothing: what a type that allows nil says. -/
def Within (T : Nat → Prop) : Option Nat → Prop := fun w => ∀ v, w = some v → T v

/-- A value of the type: what a type with no nil says. -/
def Filled (T : Nat → Prop) : Option Nat → Prop := fun w => ∃ v, w = some v ∧ T v

/-- For a type that allows nil, the values written and the values a loader
brings are all that count. How an object came to be does not. -/
theorem within {T : Nat → Prop} {events : List Event}
    (writes : ∀ o v, (Event.init o v ∈ events ∨ Event.write o v ∈ events) → T v)
    (loads : ∀ o v, Event.revive o (some v) ∈ events → T v) :
    ∀ o, Fine (Within T) (run events o) := by
  apply kept
  intro e mem
  cases e with
  | new o => trivial
  | init o v => intro v' eq; cases eq; exact writes o _ (Or.inl mem)
  | escape o => intro v' eq; cases eq
  | write o v => intro v' eq; cases eq; exact writes o _ (Or.inr mem)
  | copy o old => trivial
  | alloc o => intro v' eq; cases eq
  | revive o w => intro v' eq; cases eq; exact loads o _ mem
  | unset o => intro v' eq; cases eq

/-- The events a type with no nil stands on: every object comes from `new`
with the write of `initialize`, or is a copy, and each write is of the type. -/
def Built (T : Nat → Prop) : Event → Prop
  | .new _ => True
  | .init _ v => T v
  | .write _ v => T v
  | .copy _ _ => True
  | _ => False

/-- For a type with no nil, every birth counts. -/
theorem filled {T : Nat → Prop} {events : List Event}
    (built : ∀ e ∈ events, Built T e) : ∀ o, Fine (Filled T) (run events o) := by
  apply kept
  intro e mem
  have b := built e mem
  cases e with
  | new o => trivial
  | init o v => exact ⟨v, rfl, b⟩
  | escape o => exact False.elim b
  | write o v => exact ⟨v, rfl, b⟩
  | copy o old => trivial
  | alloc o => exact False.elim b
  | revive o w => exact False.elim b
  | unset o => exact False.elim b

/-- A birth behind `initialize` is an effect on the class: some body has the
class and gives a name that allocates. Where the class is closed and quiet
for that name, as `HeldObjects.unreached` asks, no such birth happens, and
the type with no nil stands on the other events alone. -/
theorem filled_of_unreached {T : Nat → Prop} {events : List Event}
    {param handing : Nat → Nat → Prop} {bodies : List HeldObjects.Body}
    {holders : List Nat} {cls allocate : Nat}
    (births : ∀ o, Event.alloc o ∈ events →
      HeldObjects.Reaches param handing bodies cls allocate)
    (closed : HeldObjects.Closed handing bodies holders cls)
    (quiet : HeldObjects.Quiet param bodies holders cls allocate)
    (rest : ∀ e ∈ events, (∀ o, e ≠ Event.alloc o) → Built T e) :
    ∀ o, Fine (Filled T) (run events o) := by
  apply filled
  intro e mem
  apply rest e mem
  intro o eq
  exact HeldObjects.unreached closed quiet (births o (eq ▸ mem))

/-! Each event left out of `Built` is needed: one of it gives a read of nil. -/

def one : Nat → Prop := fun v => v = 1

example : run [.new 0, .init 0 1, .copy 1 0] 1 = .seen (some 1) := by decide
example : run [.alloc 0] 0 = .seen none := by decide
example : run [.new 0, .escape 0] 0 = .seen none := by decide
example : run [.revive 0 none] 0 = .seen none := by decide
example : run [.new 0, .init 0 1, .unset 0] 0 = .seen none := by decide
example : run [.new 0, .escape 0, .copy 1 0] 1 = .seen none := by decide
/-- A loader can bring a value no write of the program gives. -/
example : run [.revive 0 (some 2)] 0 = .seen (some 2) := by decide

end Sigfactory.BornObjects

#print axioms Sigfactory.BornObjects.kept
#print axioms Sigfactory.BornObjects.within
#print axioms Sigfactory.BornObjects.filled
#print axioms Sigfactory.BornObjects.filled_of_unreached
