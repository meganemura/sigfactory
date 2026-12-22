/-
Which code of the app can have an object, and so act on it?

A type that stands on "nothing replaces this value" asks who can write the
value. A write needs two things: the object that owns the value, and the key
of the write. `Rails.application = x` needs `Rails` and the name
`application=`; `@size = nil` needs an object of the class and the name
`@size`; `const_set(:LIMIT, 5)` needs the module and `:LIMIT`.
ShownCallers answers for the key. This file answers for the object.

Code comes by an object in a fixed number of ways, which are the forms of an
expression: it reads the object's constant, it runs with the object as
`self`, a call it makes returns the object, or it is handed the object, by
other code of the app or by a library. The proof is an induction over one
run: the first body to have the object got it in one of the first ways, and
each later one from a body that had it. So a set of bodies is accepted
together as the holders, and every effect on the object is at a site of a
holder, or at a site written on the object's constant.

A body is a def, a block, the inside of a class, or the top of a file. The model is
coarse on purpose: a body that has the object may use it at every site it
holds, and may hand it to every body it gives anything to. A reader of the
texts that answers this table can be wrong only by answering too much.

Objects, keys, and bodies are numbers, as in ShownCallers.
-/
namespace Sigfactory.HeldObjects

/-- What a text writes where the key of an effect is taken: the method's
name of a call, or the name given to `instance_variable_set`. A literal
spells it, `own` is the parameter of the body handed on as it came, and
`any` is anything else: a computed name, or a call that takes no name and
touches every key, as `prepend` does to the methods of a class. -/
inductive Name where
  | lit (key : Nat)
  | own
  | any
  deriving DecidableEq, Repr

/-- The keys a `Name` can stand for in the body `u`, where `param u k` says
that the body's parameter can be `k` in a run. -/
def Name.Gives (param : Nat → Nat → Prop) (u : Nat) : Name → Nat → Prop
  | .lit k, m => m = k
  | .own, m => param u m
  | .any, _ => True

instance (param : Nat → Nat → Prop) [DecidableRel param] (u : Nat) (n : Name) (m : Nat) :
    Decidable (n.Gives param u m) := by
  cases n <;> unfold Name.Gives <;> infer_instance

/-- What the texts show of one body.

* `selves`: the objects that can be `self` in it. A def can run on every
  instance of what it is written on, whoever makes the call, so this is a
  question to the booted app's ancestors and not to the callers.
* `values`: the objects whose constant it reads as a value: assigned,
  passed, returned, or the receiver of a call that may hand its receiver on.
* `finds`: it holds a call that can return an object nobody handed it, such
  as `const_get`, `ObjectSpace`, or `x.class` for a class.
* `passes`: the bodies it can hand a value to: the ones it calls, the ones that
  call it and get its result, and the ones that read a variable it writes.
* `sends`: the keys of the effects it runs on a value it has.
* `direct`: the effects it runs on an object's constant, written at the
  site, as `Rails.env` is. Such a site makes the body no holder. -/
structure Body where
  id : Nat
  selves : List Nat := []
  values : List Nat := []
  finds : Bool := false
  passes : List Nat := []
  sends : List Name := []
  direct : List (Nat × Name) := []
  deriving Repr

/-- `Has handing bodies u o`: in some run, the body `u` has the object `o`.
`handing u o` says that a library, or Ruby itself, hands `o` to `u`: as a
parameter, as the `self` of a block, as the result of a call that is not a
lookup, or in a variable. -/
inductive Has (handing : Nat → Nat → Prop) (bodies : List Body) : Nat → Nat → Prop
  | self {x : Body} {o : Nat} : x ∈ bodies → o ∈ x.selves → Has handing bodies x.id o
  | value {x : Body} {o : Nat} : x ∈ bodies → o ∈ x.values → Has handing bodies x.id o
  | found {x : Body} {o : Nat} : x ∈ bodies → x.finds = true → Has handing bodies x.id o
  | handed {x : Body} {o : Nat} : x ∈ bodies → handing x.id o → Has handing bodies x.id o
  | passed {x : Body} {v o : Nat} :
      x ∈ bodies → Has handing bodies x.id o → v ∈ x.passes → Has handing bodies v o

/-- `Reaches param handing bodies o m`: in some run, the app's code runs the
effect keyed `m` on `o`. It is written on the constant, or it is run by a
body that has the object. -/
inductive Reaches (param handing : Nat → Nat → Prop) (bodies : List Body) : Nat → Nat → Prop
  | written {x : Body} {o m : Nat} {n : Name} :
      x ∈ bodies → (o, n) ∈ x.direct → n.Gives param x.id m → Reaches param handing bodies o m
  | sent {x : Body} {o m : Nat} {n : Name} :
      x ∈ bodies → Has handing bodies x.id o → n ∈ x.sends → n.Gives param x.id m →
      Reaches param handing bodies o m

/-- The conditions on the texts under which `holders` are all the bodies that
can have `o`.

* started: a body that can run as the object, reads its constant as a value,
  holds a lookup, or is handed the object by a library, is a holder.
* handed: every body a holder gives a value to is a holder. -/
def Closed (handing : Nat → Nat → Prop) (bodies : List Body) (holders : List Nat) (o : Nat) : Prop :=
  (∀ x ∈ bodies, (o ∈ x.selves ∨ o ∈ x.values ∨ x.finds = true ∨ handing x.id o) → x.id ∈ holders) ∧
  (∀ x ∈ bodies, x.id ∈ holders → ∀ v ∈ x.passes, v ∈ holders)

instance (handing : Nat → Nat → Prop) [DecidableRel handing] (bodies : List Body) (holders : List Nat)
    (o : Nat) : Decidable (Closed handing bodies holders o) := by
  unfold Closed; infer_instance

/-- No site that can reach `o` runs the key `w`: none written on the
constant, and none in a holder. -/
def Quiet (param : Nat → Nat → Prop) (bodies : List Body) (holders : List Nat) (o w : Nat) : Prop :=
  (∀ x ∈ bodies, ∀ p ∈ x.direct, p.1 = o → ¬ p.2.Gives param x.id w) ∧
  (∀ x ∈ bodies, x.id ∈ holders → ∀ n ∈ x.sends, ¬ n.Gives param x.id w)

instance (param : Nat → Nat → Prop) [DecidableRel param] (bodies : List Body) (holders : List Nat)
    (o w : Nat) : Decidable (Quiet param bodies holders o w) := by
  unfold Quiet; infer_instance

/-- Every body that has the object in a run is one of the holders. -/
theorem held {handing : Nat → Nat → Prop} {bodies : List Body} {holders : List Nat} {o u : Nat}
    (closed : Closed handing bodies holders o) (has : Has handing bodies u o) : u ∈ holders := by
  induction has with
  | self x_in o_in => exact closed.1 _ x_in (.inl o_in)
  | value x_in o_in => exact closed.1 _ x_in (.inr (.inl o_in))
  | found x_in finds => exact closed.1 _ x_in (.inr (.inr (.inl finds)))
  | handed x_in gave => exact closed.1 _ x_in (.inr (.inr (.inr gave)))
  | passed x_in _ v_in ih => exact closed.2 _ x_in (ih closed) _ v_in

/-- Every effect the app's code runs on the object is at a site the table
shows: written on the constant, or in a holder. -/
theorem shown {param handing : Nat → Nat → Prop} {bodies : List Body} {holders : List Nat}
    {o m : Nat} (closed : Closed handing bodies holders o) (run : Reaches param handing bodies o m) :
    ∃ x ∈ bodies, (∃ n, (o, n) ∈ x.direct ∧ n.Gives param x.id m) ∨
      (x.id ∈ holders ∧ ∃ n ∈ x.sends, n.Gives param x.id m) := by
  cases run with
  | written x_in at_site gives => exact ⟨_, x_in, .inl ⟨_, at_site, gives⟩⟩
  | sent x_in has n_in gives => exact ⟨_, x_in, .inr ⟨held closed has, _, n_in, gives⟩⟩

/-- The use: where no site that can reach the object runs the key, the
app's code never runs that effect on it, whatever hides a name elsewhere. -/
theorem unreached {param handing : Nat → Nat → Prop} {bodies : List Body} {holders : List Nat}
    {o w : Nat} (closed : Closed handing bodies holders o) (quiet : Quiet param bodies holders o w) :
    ¬ Reaches param handing bodies o w := by
  intro run
  obtain ⟨x, x_in, at_site | ⟨holds, n, n_in, gives⟩⟩ := shown closed run
  · obtain ⟨n, n_in, gives⟩ := at_site
    exact quiet.1 x x_in (o, n) n_in rfl gives
  · exact quiet.2 x x_in holds n n_in gives

/-- A reader that answers more keys for a parameter loses no effect. -/
theorem Reaches.wider {param wide handing : Nat → Nat → Prop} {bodies : List Body} {o m : Nat}
    (more : ∀ x ∈ bodies, ∀ k, param x.id k → wide x.id k)
    (run : Reaches param handing bodies o m) : Reaches wide handing bodies o m := by
  have gives : ∀ x ∈ bodies, ∀ n : Name, n.Gives param x.id m → n.Gives wide x.id m := by
    intro x x_in n h
    cases n with
    | lit k => exact h
    | own => exact more x x_in m h
    | any => exact h
  cases run with
  | written x_in at_site h => exact .written x_in at_site (gives _ x_in _ h)
  | sent x_in has n_in h => exact .sent x_in has n_in (gives _ x_in _ h)

section Examples

def nothing : Nat → Nat → Prop := fun _ _ => False
instance : DecidableRel nothing := fun _ _ => instDecidableFalse

/-- The object 7 is `Rails`, the key 1 is `application=`, and 2 is `env`.
Body 0 reads `Rails.env`. Body 1 runs a method by a name it puts together,
on a record. Nobody has the object, so the computed name cannot reach it. -/
def apart : List Body :=
  [{ id := 0, direct := [(7, .lit 2)] }, { id := 1, sends := [.any] }]

example : Closed nothing apart [] 7 ∧ Quiet nothing apart [] 7 1 := by decide
example : ¬ Reaches nothing nothing apart 7 1 :=
  unreached (holders := []) (by decide) (by decide)

/-- A body may keep the object where it and all it hands the object to
spell what they run. Body 0 keeps `Rails` in a variable that body 1 reads,
and body 1 calls `env` on it. Body 2 computes a name and is handed nothing. -/
def kept : List Body :=
  [{ id := 0, values := [7], passes := [1] }, { id := 1, sends := [.lit 2] }, { id := 2, sends := [.any] }]

example : Closed nothing kept [0, 1] 7 ∧ Quiet nothing kept [0, 1] 7 1 := by decide

/- Each way to come by the object is needed: with it and one computed name,
the writer runs. -/

/-- As `self`: a def on `Module` runs with `Rails` as its self. -/
example : Reaches nothing nothing [{ id := 0, selves := [7], sends := [.any] }] 7 1 :=
  .sent (x := { id := 0, selves := [7], sends := [.any] }) (.head _) (.self (.head _) (.head _))
    (.head _) trivial

/-- As a value: `mod = Rails`. -/
example : Reaches nothing nothing [{ id := 0, values := [7], sends := [.any] }] 7 1 :=
  .sent (x := { id := 0, values := [7], sends := [.any] }) (.head _) (.value (.head _) (.head _))
    (.head _) trivial

/-- By a lookup: `Object.const_get(name)`. -/
example : Reaches nothing nothing [{ id := 0, finds := true, sends := [.any] }] 7 1 :=
  .sent (x := { id := 0, finds := true, sends := [.any] }) (.head _) (.found (.head _) rfl)
    (.head _) trivial

/-- From a library: `included(base)`, or a block's parameter. -/
example : Reaches nothing (fun u o => u = 0 ∧ o = 7) [{ id := 0, sends := [.any] }] 7 1 :=
  .sent (x := { id := 0, sends := [.any] }) (.head _) (.handed (.head _) ⟨rfl, rfl⟩) (.head _) trivial

/-- From another body: the computed name is in the body the object is
passed to, not in the one that reads the constant. -/
example : Reaches nothing nothing
    [{ id := 0, values := [7], passes := [1] }, { id := 1, sends := [.any] }] 7 1 :=
  .sent (x := { id := 1, sends := [.any] }) (.tail _ (.head _))
    (.passed (x := { id := 0, values := [7], passes := [1] }) (.head _) (.value (.head _) (.head _))
      (.head _))
    (.head _) trivial

/-- On the constant itself: `Rails.public_send(name, value)`. -/
example : Reaches nothing nothing [{ id := 0, direct := [(7, .any)] }] 7 1 :=
  .written (x := { id := 0, direct := [(7, .any)] }) (.head _) (.head _) trivial

end Examples

#print axioms held
#print axioms unreached

end Sigfactory.HeldObjects
