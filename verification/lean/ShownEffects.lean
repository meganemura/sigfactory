import ShownCallers
import HeldObjects

/-
An effect happens only where the texts show its object and its key.

A type that stands on "nothing replaces this value" has one question to
answer: can the app's code run the write? The write needs the object that
owns the value and the key of the write, so a rule may close either side.
HeldObjects closes the object: the bodies that can have it. ShownCallers
closes the key: the names a parameter can hold. This file joins them, so a
rule need not give up every type of an app for one computed name. A body
that computes a name takes a type away only where it can have the object,
and a name that comes in through a parameter only where a caller spells the
key.

What stays outside is said in the two files: a library that calls an app's
method on its own, or hands the app the object, and code that runs from a
string no reader of the texts read.
-/
namespace Sigfactory.ShownEffects

open Sigfactory.HeldObjects (Body Name Reaches Quiet)

/-- Bodies are numbered as the methods of ShownCallers are, so the parameter
of a body is the one whose callers are counted there. Where the names are
closed for every body that hands its parameter on as a key, and the object
is closed, the app's code runs no effect that the table does not show. -/
theorem unreached {lib : Nat → Prop} {sites : List ShownCallers.Site} {acc : List Nat}
    {handing : Nat → Nat → Prop} {bodies : List Body} {holders : List Nat} {o w : Nat}
    (names : ShownCallers.Closed lib sites acc)
    (counted : ∀ x ∈ bodies, (Name.own ∈ x.sends ∨ ∃ p ∈ x.direct, p.2 = Name.own) → x.id ∈ acc)
    (objects : HeldObjects.Closed handing bodies holders o)
    (quiet : Quiet (ShownCallers.Shown sites) bodies holders o w) :
    ¬ Reaches (ShownCallers.Runs lib sites) handing bodies o w := by
  intro run
  apply HeldObjects.unreached objects quiet
  cases run with
  | @written x _ _ n x_in at_site gives =>
    refine .written x_in at_site ?_
    cases n with
    | lit k => exact gives
    | own => exact ShownCallers.shown names gives (counted x x_in (.inr ⟨_, at_site, rfl⟩))
    | any => exact gives
  | @sent x _ _ n x_in has n_in gives =>
    refine .sent x_in has n_in ?_
    cases n with
    | lit k => exact gives
    | own => exact ShownCallers.shown names gives (counted x x_in (.inl n_in))
    | any => exact gives

section Examples

/-- Method 1 pages through records by `public_send(direction, size)`, and
its two callers write `:first` (10) and `:last` (11). It is written on a
class, so it could run with the module 7 as `self`. The key 20 is
`const_set`: no caller spells it, so the constants of the module stay. -/
def pager : List ShownCallers.Site := [⟨none, .lit 1, .lit 10⟩, ⟨none, .lit 1, .lit 11⟩]
def onClass : List Body := [{ id := 1, selves := [7], sends := [.own] }]

example : ¬ Reaches (ShownCallers.Runs ShownCallers.nobody pager) HeldObjects.nothing onClass 7 20 :=
  unreached (acc := [1]) (holders := [1]) (by decide) (by decide) (by decide) (by decide)

/-- With a third caller that computes the direction, the names are open,
and the same body runs the key. -/
example : Reaches (ShownCallers.Runs ShownCallers.nobody (⟨none, .lit 1, .computed⟩ :: pager))
    HeldObjects.nothing onClass 7 20 :=
  .sent (x := { id := 1, selves := [7], sends := [.own] }) (.head _) (.self (.head _) (.head _))
    (.head _) (.top (s := ⟨none, .lit 1, .computed⟩) (.head _) rfl rfl trivial)

end Examples

#print axioms unreached

end Sigfactory.ShownEffects
