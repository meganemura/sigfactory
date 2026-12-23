/- What Surfguard gives, for every application.

   `resolve_public_ips` leaves the refused addresses out of the resolved
   ones, puts one family ahead of the other, and gives the text of each.
   The model takes an address as any type, with its text, its family, and
   whether it is refused. Whatever the resolver gave and whatever is
   refused, each element of the list is the text of a resolved address
   (`each_is_the_text_of_an_address`), and no refused address is among
   those (`no_refused_address`). A conjunction or a disjunction of answers
   that are true or false is one too, which needs no theorem. Ruby decodes
   what the conformance saw. -/
namespace Sigfactory.PublicAddresses

variable {A : Type}

/-- The addresses that are given: those not refused, one family first. -/
def given (refused v4 : A → Bool) (addresses : List A) : List A :=
  let left := addresses.filter (fun a => !refused a)
  left.filter v4 ++ left.filter (fun a => !v4 a)

theorem no_refused_address (refused v4 : A → Bool) (addresses : List A) :
    ∀ a ∈ given refused v4 addresses, a ∈ addresses ∧ refused a = false := by
  intro a mem
  simp only [given, List.mem_append, List.mem_filter, Bool.not_eq_true'] at mem
  rcases mem with h | h <;> exact ⟨h.1.1, h.1.2⟩

theorem each_is_the_text_of_an_address (text : A → String) (refused v4 : A → Bool) (addresses : List A) :
    ∀ t ∈ (given refused v4 addresses).map text, ∃ a ∈ addresses, text a = t := by
  intro t mem
  obtain ⟨a, here, same⟩ := List.mem_map.mp mem
  exact ⟨a, (no_refused_address refused v4 addresses a here).1, same⟩

/-- What a value is: a String, true or false, or something else. -/
inductive Kind where
  | text | truth | other
  deriving DecidableEq, Repr

/-- The checkers `certify` asks about one run. -/
def listsAgree (seen : List (List Kind)) : Bool := seen.any (·.length == 2) && seen.all (·.all (· == .text))

def answersAgree (seen : List Kind) : Bool := !seen.isEmpty && seen.all (· == .truth)

theorem listsAgree_sound (seen : List (List Kind)) (h : listsAgree seen = true) : ∀ row ∈ seen, ∀ k ∈ row, k = .text := by
  simp only [listsAgree, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

theorem answersAgree_sound (seen : List Kind) (h : answersAgree seen = true) : ∀ k ∈ seen, k = .truth := by
  simp only [answersAgree, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

end Sigfactory.PublicAddresses
