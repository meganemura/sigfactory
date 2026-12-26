/- What respond_to hands to its block, for every sequence of calls.

   A call makes one collector and gives it to the block. No call keeps
   it, so the object a block gets is the one its own call made
   (`given_is_made`), and two calls give two objects (`calls_differ`).
   Ruby decodes the observations of one run. -/
namespace Sigfactory.FormatCollectors

/-- The objects the blocks of n calls get, each by its class and the count of objects made before it. -/
def given (made : String) (n : Nat) : List (String × Nat) := (List.range n).map (made, ·)

theorem given_is_made (made : String) (n : Nat) : ∀ object ∈ given made n, object.1 = made := by
  simp [given]

theorem calls_differ (made : String) (n : Nat) : (given made n).Nodup := by
  simp only [given, List.Nodup, List.pairwise_map]
  exact List.nodup_range.imp (by intro a b h; simpa using h)

/-- What the conformance saw: the class each call gave, and whether two calls gave two objects. -/
def agrees (made : String) (seen : List String) (again : Bool) : Bool :=
  !seen.isEmpty && seen == (given made seen.length).map (·.1) && again

end Sigfactory.FormatCollectors
