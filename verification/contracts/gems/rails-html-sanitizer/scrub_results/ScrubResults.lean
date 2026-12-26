/- What `PermitScrubber#scrub` and `scrub_attribute?` give, for every node
   and every subclass.

   A subclass may override each question that `scrub` asks on the way
   (`skip_node?`, `keep_node?`, `scrub_node`), so each answer is an input
   here. Every way out of the body names one of the two marks. -/
namespace Sigfactory.ScrubResults

inductive Mark where
  | go | stop
  deriving DecidableEq

/-- The whole body. `scrubbed` is whether `scrub_node(node) == CONTINUE`,
    which any value of a subclass's `scrub_node` answers. -/
def scrub (escaped skipped kept scrubbed : Bool) : Mark :=
  if escaped then .go else if skipped then .go else if kept then .go else if scrubbed then .go else .stop

/-- It stops only for a node that is dropped and whose `scrub_node` does
    not say to go on. -/
theorem it_stops_only_for_a_dropped_node (escaped skipped kept scrubbed : Bool)
    (h : scrub escaped skipped kept scrubbed = .stop) :
    escaped = false ∧ skipped = false ∧ kept = false ∧ scrubbed = false := by
  cases escaped <;> cases skipped <;> cases kept <;> cases scrubbed <;> simp_all [scrub]

/-- What an `include?` of any class gives, as Ruby's `!` reads it. -/
inductive Answer where
  | nothing | no | other

/-- `!answer`. -/
def refused : Answer → Bool
  | .nothing => true
  | .no => true
  | .other => false

def marks : List String :=
  [scrub false true false false, scrub false false true false, scrub false false false false, scrub false false false true].map
    fun | .go => "go" | .stop => "stop"

def asked : List String := [Answer.other, .no, .nothing].map fun answer => if refused answer then "TrueClass" else "FalseClass"

def agrees (seen : List String) (name : String) (answers : List String) : Bool :=
  seen == marks && name == "Object" && answers == asked

theorem agrees_sound (seen : List String) (name : String) (answers : List String) (h : agrees seen name answers = true) :
    seen = marks ∧ name = "Object" ∧ answers = asked := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

end Sigfactory.ScrubResults
