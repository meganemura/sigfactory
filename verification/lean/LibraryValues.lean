/-
The one premise a type may stand on: no code replaces a value that a library
holds under a hidden name.

`HeldObjects.unreached` asks a rule to answer every way code comes by an
object and every name a site can give. For a value a library holds, such as
`Time.zone` or `Rails.application`, three of those are taken as absent and
are no longer shown: a name the code computes, a string that is run, and a
lookup that does not write the constant. This file states that as one named
hypothesis, `NoHiddenReplacement`. It holds a proof that the object is a
library's, so no statement about a class or a constant of the app can
assume it: for those `HeldObjects.unreached` stays the statement.

What a rule still has to show is everything in plain sight, and under the
premise it may close the key alone: `unreached_by_name`.

The product states the premise once, as the text of
`Sigfactory::Contracts::LIBRARY_VALUES`, and its documents call it "library
values". `NoHiddenReplacement` is that text as a hypothesis.

The premise is not proved here and cannot be. `lookup` below is a program
where it is false, so a type that rests on it is recorded as resting on it.
-/
import HeldObjects

namespace Sigfactory.LibraryValues

open HeldObjects

/-- A body as it stands in plain sight: without its lookup, and without the
names it computes. -/
def Body.plain (x : Body) : Body :=
  { x with
    finds := false
    sends := x.sends.filter (· ≠ Name.any)
    direct := x.direct.filter (·.2 ≠ Name.any) }

/-- No code replaces the library's value `o` by the writer `w` under a hidden
name. `all` is every body that runs and `read` the bodies a reader read: a
string that is run is a body of `all` alone. The premise says that an effect
of all the code is one that the bodies read make in plain sight. -/
structure NoHiddenReplacement (library : Nat → Prop) (param handing : Nat → Nat → Prop)
    (all read : List Body) (o w : Nat) : Prop where
  /-- The premise is for a value a library holds, and for nothing else. -/
  library_value : library o
  in_sight : Reaches param handing all o w → Reaches param handing (read.map Body.plain) o w

/-- Every effect has a site: a body that gives the name, on the object or in
a send. -/
theorem site {param handing : Nat → Nat → Prop} {bodies : List Body} {o m : Nat}
    (reached : Reaches param handing bodies o m) :
    ∃ x ∈ bodies, ∃ n, ((o, n) ∈ x.direct ∨ n ∈ x.sends) ∧ n.Gives param x.id m := by
  cases reached with
  | written mem at_site gives => exact ⟨_, mem, _, Or.inl at_site, gives⟩
  | sent mem _ at_site gives => exact ⟨_, mem, _, Or.inr at_site, gives⟩

/-- Under the premise, a rule shows the object closed and quiet from what is
in plain sight, and no code at all replaces the value. -/
theorem unreached {library : Nat → Prop} {param handing : Nat → Nat → Prop}
    {all read : List Body} {holders : List Nat} {o w : Nat}
    (premise : NoHiddenReplacement library param handing all read o w)
    (closed : Closed handing (read.map Body.plain) holders o)
    (quiet : Quiet param (read.map Body.plain) holders o w) :
    ¬ Reaches param handing all o w :=
  fun reached => HeldObjects.unreached closed quiet (premise.in_sight reached)

/-- Under the premise a rule may close the key alone, and ask nothing of who
has the object: where no body read gives the writer's name in plain sight,
no code replaces the value. -/
theorem unreached_by_name {library : Nat → Prop} {param handing : Nat → Nat → Prop}
    {all read : List Body} {o w : Nat}
    (premise : NoHiddenReplacement library param handing all read o w)
    (unspelled : ∀ x ∈ read, ∀ n, n ≠ Name.any →
      ((o, n) ∈ x.direct ∨ n ∈ x.sends) → ¬ n.Gives param x.id w) :
    ¬ Reaches param handing all o w := by
  intro reached
  obtain ⟨body, mem, n, at_site, gives⟩ := site (premise.in_sight reached)
  obtain ⟨x, read_mem, rfl⟩ := List.mem_map.mp mem
  have named : n ≠ Name.any ∧ ((o, n) ∈ x.direct ∨ n ∈ x.sends) := by
    cases at_site with
    | inl direct =>
      simp [Body.plain] at direct
      exact ⟨direct.2, Or.inl direct.1⟩
    | inr sends =>
      simp [Body.plain] at sends
      exact ⟨sends.2, Or.inr sends.1⟩
  exact unspelled x read_mem n named.1 named.2 gives

/-! The premise can be false: a body that finds the value and sends a name it
computes replaces it, and nothing in plain sight does. -/

abbrev lookup : List Body := [{ id := 0, finds := true, sends := [.any] }]

example : Reaches nothing nothing lookup 7 1 :=
  .sent (x := { id := 0, finds := true, sends := [.any] }) (n := .any) (.head _)
    (.found (.head _) rfl) (.head _) trivial

example : ¬ Reaches nothing nothing (lookup.map Body.plain) 7 1 := by
  intro reached
  obtain ⟨body, mem, n, at_site, _⟩ := site reached
  simp [lookup, Body.plain] at mem
  subst mem
  simp at at_site

example (library : Nat → Prop) : ¬ NoHiddenReplacement library nothing nothing lookup lookup 7 1 := by
  intro premise
  have reached : Reaches nothing nothing lookup 7 1 :=
    .sent (x := { id := 0, finds := true, sends := [.any] }) (n := .any) (.head _)
      (.found (.head _) rfl) (.head _) trivial
  obtain ⟨body, mem, n, at_site, _⟩ := site (premise.in_sight reached)
  simp [lookup, Body.plain] at mem
  subst mem
  simp at at_site

/-! A replacement in plain sight still counts: a body that reads the constant
and sends the writer's name reaches the value with the premise or without. -/

abbrev written : List Body := [{ id := 0, values := [7], sends := [.lit 1] }]

example : Reaches nothing nothing (written.map Body.plain) 7 1 :=
  .sent (x := Body.plain { id := 0, values := [7], sends := [.lit 1] }) (n := .lit 1) (.head _)
    (.value (.head _) (.head _)) (by decide) rfl

/-! One hidden name needs no premise. A site that computes its name and
passes nothing runs no method that needs an argument, whatever name it
computes: Ruby raises ArgumentError before the body starts. So where every
writer of the value needs an argument, which `Method#parameters` answers in
the booted app, such a site is no way to replace the value, and a type that
meets only such sites does not rest on `NoHiddenReplacement`.

A site passes something where it has a positional argument, a splat, a
keyword, or a keyword splat: an empty splat passes nothing when it runs, and
the text does not show that it is empty. A block is not an argument. -/

/-- A site of a send: the name it gives and whether it passes anything. -/
structure Site where
  name : Name
  passes : Bool

/-- A site runs a method where its name gives the method and the method gets
the argument it needs. -/
def Site.Runs (param : Nat → Nat → Prop) (u : Nat) (needs : Nat → Prop) (s : Site) (m : Nat) : Prop :=
  s.name.Gives param u m ∧ (needs m → s.passes = true)

/-- A send that passes nothing runs no writer that needs an argument. -/
theorem bare_send {param : Nat → Nat → Prop} {u w : Nat} {needs : Nat → Prop} {s : Site}
    (needed : needs w) (bare : s.passes = false) : ¬ s.Runs param u needs w := by
  intro runs
  have passed := runs.2 needed
  rw [bare] at passed
  exact Bool.noConfusion passed

/-- Where each site of a body either passes nothing or gives a name in plain
sight that is not the writer's, no site runs the writer. No premise is used:
the computed names among them are all on sends that pass nothing. -/
theorem unrun {param : Nat → Nat → Prop} {u w : Nat} {needs : Nat → Prop} {sites : List Site}
    (needed : needs w)
    (each : ∀ s ∈ sites, s.passes = false ∨ ¬ s.name.Gives param u w) :
    ∀ s ∈ sites, ¬ s.Runs param u needs w := by
  intro s mem runs
  cases each s mem with
  | inl bare => exact bare_send needed bare runs
  | inr other => exact other runs.1

/-- The condition on the writer is needed: a writer that takes nothing is run
by a send that passes nothing and computes its name. -/
example : (Site.mk .any false).Runs nothing 0 (fun _ => False) 1 :=
  ⟨trivial, fun needed => needed.elim⟩

end Sigfactory.LibraryValues

#print axioms Sigfactory.LibraryValues.unreached
#print axioms Sigfactory.LibraryValues.unreached_by_name
#print axioms Sigfactory.LibraryValues.unrun
