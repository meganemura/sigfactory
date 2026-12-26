/- What `ActiveModel::Errors#full_messages` gives for every way a list of
   errors comes to be.

   The errors lie in one variable. `initialize` puts an empty list there,
   `add` and the like put errors in it, and a dup takes the copy of the
   list. `copy!` takes the copy that another object gives, which may be
   anything. So the messages are a list as long as no `copy!` ran, and each
   message is what the error was given. -/
namespace Sigfactory.ErrorMessages

/-- The collection that the variable holds. -/
inductive Held (Message : Type) where
  | list (errors : List Message)
  | other

inductive Step (Message : Type) where
  | add (error : Message)
  | clear
  | dup
  | copy (from_ : Held Message)

def step {Message : Type} (held : Held Message) : Step Message → Held Message
  | .add error => match held with | .list errors => .list (errors ++ [error]) | .other => .other
  | .clear => match held with | .list _ => .list [] | .other => .other
  | .dup => held
  | .copy given => given

def Step.copies {Message : Type} : Step Message → Bool
  | .copy _ => true
  | _ => false

def Held.isList {Message : Type} : Held Message → Bool
  | .list _ => true
  | .other => false

/-- With no `copy!`, the variable holds a list after any steps. -/
theorem holds_a_list {Message : Type} (steps : List (Step Message)) (held : Held Message) (start : held.isList = true)
    (none : ∀ each ∈ steps, each.copies = false) : (steps.foldl step held).isList = true := by
  induction steps generalizing held with
  | nil => exact start
  | cons first rest ih =>
    refine ih _ ?_ (fun each h => none each (List.mem_cons_of_mem _ h))
    have kept := none first List.mem_cons_self
    cases held <;> cases first <;> simp_all [step, Step.copies, Held.isList]

/-- One `copy!` is enough to put something else there. -/
theorem copy_may_break_it {Message : Type} : (([.copy .other] : List (Step Message)).foldl step (.list [])).isList = false := rfl

/-- The checker `certify` asks. -/
def agrees (lists messages : List String) (copied : String) : Bool :=
  lists.length == 3 && lists.all (· == "Array") && messages == ["String", "Integer"] && copied != "Array"

theorem agrees_sound (lists messages : List String) (copied : String) (h : agrees lists messages copied = true) :
    (∀ name ∈ lists, name = "Array") ∧ messages = ["String", "Integer"] ∧ copied ≠ "Array" := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq, bne_iff_ne] at h
  exact ⟨h.1.1.2, h.1.2, h.2⟩

end Sigfactory.ErrorMessages
