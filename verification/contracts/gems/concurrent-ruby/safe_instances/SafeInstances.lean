/- What `new` of SafeInitialization gives, for every application.

   Its body is `super(*args, &block)` with an `ensure` that only waits. The
   model takes a class as a number and Ruby's own `new` as an object of the
   class it runs on, with whatever `initialize` returns thrown away. The
   value of a def with an `ensure` is the value of its body, so the object
   is of the class that `new` was called on (`own_class`), and what
   `initialize` or the wait returns has no part in it
   (`ends_do_not_count`). Ruby decodes what the conformance saw. -/
namespace Sigfactory.SafeInstances

structure Object where
  of : Nat
deriving DecidableEq

/-- Ruby's own `new`: `initialize` runs and its value is dropped. -/
def rubyNew {α : Type} (start : Object → α) (cls : Nat) : Object :=
  let made : Object := ⟨cls⟩
  let _ := start made
  made

/-- A body with an `ensure`: the value of the ensure is dropped. -/
def ensured {α β : Type} (body : α) (wait : β) : α := (body, wait).1

def safeNew {α β : Type} (start : Object → α) (wait : β) (cls : Nat) : Object :=
  ensured (rubyNew start cls) wait

theorem own_class {α β : Type} (start : Object → α) (wait : β) (cls : Nat) :
    (safeNew start wait cls).of = cls := rfl

theorem ends_do_not_count {α β γ δ : Type} (f : Object → α) (g : Object → γ) (w : β) (v : δ) (cls : Nat) :
    safeNew f w cls = safeNew g v cls := rfl

/-- The checker `certify` asks about one run: whether each class gave an
    object of its own. -/
def agrees (parent child otherEnd : Bool) : Bool := parent && child && otherEnd

theorem agrees_sound (parent child otherEnd : Bool) (h : agrees parent child otherEnd = true) :
    parent = true ∧ child = true ∧ otherEnd = true := by
  simp only [agrees, Bool.and_eq_true] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

end Sigfactory.SafeInstances
