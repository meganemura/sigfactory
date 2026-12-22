/-
When are the calls of a method that the texts show all of its calls?

A method that uses its parameter as a name, as `public_send(direction, size)`
does, or `class_eval "def #{name}"`, is safe to read only when the values the
parameter can hold are known. The texts show some calls with a literal there.
This file proves when those are all of them.

The difficulty is the circle: a method that runs another by a name it is
given can run any method, also the one whose callers are being counted, and
whether it does depends on its own callers. The proof is an induction over
one run: the first such call of a run was reached by calls the texts show,
so its name is one of the literals, and so on for each later one. So a set
of methods is accepted together, and no order among them is asked for.

The neighbours take the sites as complete and prove what follows from that
(CallerRoots, CallerUnion). This file proves the completeness they assume,
from four conditions on the texts and one premise about libraries.

Names are numbers: a string would bring in Classical.choice.
-/
namespace Sigfactory.ShownCallers

/-- What a text writes where a value is taken: a literal that spells it, the
parameter of the method around it handed on as it came, or anything else.
The reader of the texts answers `computed` wherever it is not sure, such as
a parameter that is assigned again or is optional. -/
inductive Arg where
  | lit (name : Nat)
  | own
  | computed
  deriving DecidableEq, Repr

def Arg.spelled : Arg → Bool
  | .lit _ => true
  | _ => false

/-- A call in the texts. `host` is the method whose body holds it, none at
the top of a file or in a class body. `name` is the method it runs, which
`send` and its kin take as a value. `arg` is what it gives at the parameter
in question. -/
structure Site where
  host : Option Nat
  name : Arg
  arg : Arg
  deriving DecidableEq, Repr

/-- The values an `Arg` can give while its host runs with `held`. A computed
one gives any value, and so does `own` where there is no host. -/
def Gives : Arg → Option Nat → Nat → Prop
  | .lit k, _, v => v = k
  | .own, some w, v => v = w
  | .own, none, _ => True
  | .computed, _, _ => True

/-- `Runs lib sites m v`: in some run, the body of `m` runs with `v` at its
parameter. A library, or Ruby itself, may call a method of `lib` with any
value. Every other call is at a site, at the top or in a body that runs. -/
inductive Runs (lib : Nat → Prop) (sites : List Site) : Nat → Nat → Prop
  | byLib {m v : Nat} : lib m → Runs lib sites m v
  | top {s : Site} {m v : Nat} : s ∈ sites → s.host = none →
      Gives s.name none m → Gives s.arg none v → Runs lib sites m v
  | call {s : Site} {h w m v : Nat} : s ∈ sites → s.host = some h → Runs lib sites h w →
      Gives s.name (some w) m → Gives s.arg (some w) v → Runs lib sites m v

/-- The texts show a call of `m` with the literal `v`. -/
def Shown (sites : List Site) (m v : Nat) : Prop :=
  ∃ s ∈ sites, s.name = .lit m ∧ s.arg = .lit v

instance (sites : List Site) (m v : Nat) : Decidable (Shown sites m v) := by
  unfold Shown; infer_instance

/-- The conditions under which the methods of `acc` are accepted together.

* quiet: no library and no part of Ruby calls one of them on its own. This
  is the premise. A reader can check most of it: the name is no operator, no
  hook, no setter, no file of a booted library spells it, and no text hands
  it on as a symbol or a string.
* named: no site takes a computed name.
* spelled: each call of an accepted method by its name gives a literal.
* handed: a parameter is used as a name only in an accepted method, and no
  literal that method is given names an accepted method. -/
def Closed (lib : Nat → Prop) (sites : List Site) (acc : List Nat) : Prop :=
  (∀ m ∈ acc, ¬ lib m) ∧
  (∀ s ∈ sites, s.name ≠ .computed) ∧
  (∀ s ∈ sites, ∀ m ∈ acc, s.name = .lit m → s.arg.spelled = true) ∧
  (∀ s ∈ sites, s.name = .own → ∃ h ∈ acc, s.host = some h ∧ ∀ k ∈ acc, ¬ Shown sites h k)

instance (lib : Nat → Prop) [DecidablePred lib] (sites : List Site) (acc : List Nat) :
    Decidable (Closed lib sites acc) := by
  unfold Closed; infer_instance

theorem Arg.lit_of_spelled {a : Arg} (h : a.spelled = true) : ∃ k, a = .lit k := by
  cases a with
  | lit k => exact ⟨k, rfl⟩
  | own => simp [Arg.spelled] at h
  | computed => simp [Arg.spelled] at h

/-- Each run of an accepted method has, at its parameter, a literal that the
texts show at a call of that method by its name. -/
theorem shown {lib : Nat → Prop} {sites : List Site} {acc : List Nat}
    (closed : Closed lib sites acc) {m v : Nat} (run : Runs lib sites m v) :
    m ∈ acc → Shown sites m v := by
  obtain ⟨quiet, named, spelled, handed⟩ := closed
  induction run with
  | byLib hl => intro ha; exact absurd hl (quiet _ ha)
  | @top s m v hs hh hn hv =>
    intro ha
    cases hname : s.name with
    | lit k =>
      rw [hname] at hn
      simp only [Gives] at hn
      subst hn
      obtain ⟨k', hk'⟩ := Arg.lit_of_spelled (spelled s hs m ha hname)
      rw [hk'] at hv
      simp only [Gives] at hv
      subst hv
      exact ⟨s, hs, hname, hk'⟩
    | own =>
      obtain ⟨h, _, hh', _⟩ := handed s hs hname
      rw [hh] at hh'
      cases hh'
    | computed => exact absurd hname (named s hs)
  | @call s h w m v hs hh _ hn hv ih =>
    intro ha
    cases hname : s.name with
    | lit k =>
      rw [hname] at hn
      simp only [Gives] at hn
      subst hn
      obtain ⟨k', hk'⟩ := Arg.lit_of_spelled (spelled s hs m ha hname)
      rw [hk'] at hv
      simp only [Gives] at hv
      subst hv
      exact ⟨s, hs, hname, hk'⟩
    | own =>
      -- The site runs the method its host was given by name. The host is
      -- accepted, so what it was given is a literal the texts show, and
      -- none of those names an accepted method.
      rw [hname] at hn
      simp only [Gives] at hn
      subst hn
      obtain ⟨h', hacc, hh', free⟩ := handed s hs hname
      rw [hh] at hh'
      cases hh'
      exact absurd (ih hacc) (free _ ha)
    | computed => exact absurd hname (named s hs)

/-- The same as a list a caller can use: the values of the parameter are
among the literals of the sites that name the method. -/
theorem covered {lib : Nat → Prop} {sites : List Site} {acc : List Nat}
    (closed : Closed lib sites acc) {m : Nat} (accepted : m ∈ acc) :
    ∀ v, Runs lib sites m v → ∃ s ∈ sites, s.name = .lit m ∧ s.arg = .lit v :=
  fun _ run => shown closed run accepted

/-- A method that only takes a name, such as a writer of constants, is an
accepted method with no body: where it is quiet and every call of it by its
name spells the name, no site that takes a name from a parameter reaches it.
So the names it is run with are the names the texts spell at its calls. -/
theorem written {lib : Nat → Prop} {sites : List Site} {acc : List Nat}
    (closed : Closed lib sites acc) {writer name : Nat} (accepted : writer ∈ acc)
    (unspelled : ¬ Shown sites writer name) : ¬ Runs lib sites writer name :=
  fun run => unspelled (shown closed run accepted)

section Examples

/-- No library calls anything. -/
def nobody : Nat → Prop := fun _ => False
instance : DecidablePred nobody := fun _ => instDecidableFalse

/-- A class macro, method 1: two class bodies call it with the literals 10
and 11, and its body runs the method of that name. Each condition holds. -/
def macroSites : List Site :=
  [⟨none, .lit 1, .lit 10⟩, ⟨none, .lit 1, .lit 11⟩, ⟨some 1, .own, .computed⟩]

example : Closed nobody macroSites [1] := by decide

example (v : Nat) (run : Runs nobody macroSites 1 v) : v = 10 ∨ v = 11 := by
  obtain ⟨s, hs, hn, hv⟩ := shown (by decide : Closed nobody macroSites [1]) run (by decide)
  simp only [macroSites, List.mem_cons, List.mem_nil_iff, or_false] at hs
  rcases hs with rfl | rfl | rfl
  · left; simpa using hv.symm
  · right; simpa using hv.symm
  · cases hn

/-- Two methods that each run what they are given, accepted together: 1 is
given 10 and 2 is given 20, and neither literal names the other. -/
def pairSites : List Site :=
  [⟨none, .lit 1, .lit 10⟩, ⟨some 1, .own, .computed⟩, ⟨none, .lit 2, .lit 20⟩, ⟨some 2, .own, .computed⟩]

example : Closed nobody pairSites [1, 2] := by decide

/-! Each condition is needed: without it, method 1 runs with 99, which no
text spells. -/

/-- spelled: one call of the method computes the value. -/
example : Runs nobody (⟨none, .lit 1, .computed⟩ :: macroSites) 1 99 :=
  .top (s := ⟨none, .lit 1, .computed⟩) List.mem_cons_self rfl rfl trivial

/-- handed: a literal the method is given names the method itself, so its
own body runs it again with any value. -/
example : Runs nobody [⟨none, .lit 1, .lit 1⟩, ⟨some 1, .own, .computed⟩] 1 99 :=
  .call (s := ⟨some 1, .own, .computed⟩) (h := 1) (w := 1) (by decide) rfl
    (.top (s := ⟨none, .lit 1, .lit 1⟩) List.mem_cons_self rfl rfl rfl) rfl trivial

/-- named: some site takes a computed name. -/
example : Runs nobody (⟨none, .computed, .computed⟩ :: macroSites) 1 99 :=
  .top (s := ⟨none, .computed, .computed⟩) List.mem_cons_self rfl trivial trivial

/-- quiet: a library calls the method. -/
example : Runs (fun m => m = 1) macroSites 1 99 := .byLib rfl

example : ¬ Shown macroSites 1 99 := by decide

end Examples

#print axioms shown
#print axioms written

end Sigfactory.ShownCallers
