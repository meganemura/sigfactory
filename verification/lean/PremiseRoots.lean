import Promises

/- The boundary of assumed --roots. A subject is a promised type with its
own executions, including calls it relies on. Give each subject its own
program slice or include all dependencies of its runs in the rows below.
A count or the spelling of a method cannot establish that coverage. -/
namespace Sigfactory.PremiseRoots
open Promises

abbrev Place := Sum Leak Flow.Place

structure Row (Subject : Type) where
  subjects : List Subject
  places : List Place
  checked : Prop

-- An unknown row has no evidence. It must stay open until its places
-- have been checked. A review stamp alone does not prove checked.
def Linked {S} (r : Row S) (s : S) (l : Place) :=
  s ∈ r.subjects ∧ l ∈ r.places

-- PremiseRoots.add concatenates subjects under the same key.
-- Removing duplicates and reordering cannot lose an existing link.
theorem grouped {S} [DecidableEq S] (a b : Row S) (out : Row S)
    (names : out.subjects.Perm (a.subjects ++ b.subjects).eraseDups)
    (places : out.places = a.places ++ b.places) (s : S) (l : Place)
    (h : Linked a s l ∨ Linked b s l) : Linked out s l := by
  unfold Linked at *
  rw [names.mem_iff, List.mem_eraseDups, places, List.mem_append, List.mem_append]
  exact h.elim (fun x => ⟨.inl x.1, .inl x.2⟩) (fun x => ⟨.inr x.1, .inr x.2⟩)

#print axioms grouped

variable {S : Type} {p : Program} {pr : Promises} {lines : Flow.Lines}
  {names : Flow.Names} {code : List Flow.Op} {input : Flow.Inputs}
  {trace : List Observation} {rows : List (Row S)} {s : S}

-- The reader must retain a link for every listed place, including
-- unread code. A shared row must justify each subject and each place.
structure Review (p : Program) (pr : Promises) (lines : Flow.Lines)
    (names : Flow.Names) (code : List Flow.Op) (rows : List (Row S)) (s : S) (events : List Observation) : Prop where
  cover : ∀ l ∈ combined p pr lines names code, ∃ r ∈ rows, Linked r s l
  sound : ∀ r ∈ rows, r.checked → ∀ e ∈ events, Linked r s (location e) → respects p pr lines e

theorem firstFailure {α} {xs : List α} {ok : α → Prop}
    (bad : ¬ ∀ x ∈ xs, ok x) :
    ∃ a x b, xs = a ++ x :: b ∧ (∀ y ∈ a, ok y) ∧ ¬ ok x := by
  induction xs with
  | nil => simp at bad
  | cons x xs ih =>
    by_cases h : ok x
    · obtain ⟨a, y, b, eq, prev, broken⟩ := ih (by simpa [h] using bad)
      exact ⟨x :: a, y, b, by simp [eq], by simpa [h] using prev, broken⟩
    · exact ⟨[], x, xs, rfl, by simp, h⟩

theorem failedRoot (review : Review p pr lines names code rows s trace)
    (ord : ordered p = true) (ran : Did p (ordinary trace))
    (sent : crossing trace = Flow.run input names code)
    (bad : ¬ ∀ e ∈ trace, respects p pr lines e) :
    ∃ r ∈ rows, s ∈ r.subjects ∧ ¬ r.checked := by
  obtain ⟨a, x, b, rfl, prev, broken⟩ := firstFailure bad
  obtain ⟨r, mem, link⟩ := review.cover _ (first_break_in_combined ord ran sent prev broken)
  exact ⟨r, mem, link.1, fun h => broken (review.sound r mem h x (by simp) link)⟩

theorem allTrue (review : Review p pr lines names code rows s trace)
    (ord : ordered p = true) (ran : Did p (ordinary trace))
    (sent : crossing trace = Flow.run input names code)
    (good : ∀ r ∈ rows, r.checked) : ∀ e ∈ trace, respects p pr lines e := by
  apply Classical.byContradiction
  intro bad
  obtain ⟨r, mem, _, failed⟩ := failedRoot review ord ran sent bad
  exact failed (good r mem)

theorem onlyLinked (review : Review p pr lines names code rows s trace)
    (ord : ordered p = true) (ran : Did p (ordinary trace))
    (sent : crossing trace = Flow.run input names code)
    (root : Row S) (others : ∀ r ∈ rows, r ≠ root → r.checked)
    (bad : ¬ ∀ e ∈ trace, respects p pr lines e) : s ∈ root.subjects := by
  obtain ⟨r, mem, link, failed⟩ := failedRoot review ord ran sent bad
  have eq : r = root := Classical.byContradiction fun ne => failed (others r mem ne)
  exact eq ▸ link

theorem missingUnknown (l : Place) (subject : S) :
    (∀ r ∈ ([] : List (Row S)), r.checked) ∧
    ¬ (∃ r ∈ ([] : List (Row S)), Linked r subject l) := by simp

#print axioms firstFailure
#print axioms failedRoot
#print axioms allTrue
#print axioms onlyLinked
#print axioms missingUnknown
end Sigfactory.PremiseRoots
