/- What the finders of a model with a password give, for every
   application.

   authenticate_by asks find_by for a row, and gives that record where
   each password it was handed is right, and nil else: a blank password
   gives nil before the query, and the new record that hides the time of
   a miss is dropped. find_by_<name>_reset_token asks for the row a token
   names, and gives it where its payload is the token's. Both give what
   the finder found, or nil: `gives_the_found`. A relation runs either
   within its own scope, which chooses the rows and not the class
   (`a_scope_gives_the_found`). Ruby decodes the observations of one
   run. -/
namespace Sigfactory.PasswordFinders

/-- The call: what the finder found, and whether the check after it holds. -/
def finds {Record : Type} (found : Option Record) (same : Record → Bool) : Option Record :=
  found.filter same

theorem gives_the_found {Record : Type} (found : Option Record) (same : Record → Bool) (record : Record)
    (h : finds found same = some record) : found = some record := by
  simp only [finds, Option.filter_eq_some_iff] at h
  exact h.1

/-- A relation hands the finder its own rows. -/
def inScope {Record : Type} (rows : List Record) (scope wanted same : Record → Bool) : Option Record :=
  finds ((rows.filter scope).find? wanted) same

theorem a_scope_gives_the_found {Record : Type} (rows : List Record) (scope wanted same : Record → Bool) (record : Record)
    (h : inScope rows scope wanted same = some record) : record ∈ rows := by
  have found := List.mem_of_find?_eq_some (gives_the_found _ same record h)
  exact (List.mem_filter.mp found).1

/-- What the conformance saw: whether a row was found, whether the check
    after it holds, and what the call gave. -/
def agrees (seen : List (Bool × Bool × Option Unit)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2.2 = finds (if row.1 then some () else none) (fun _ => row.2.1)))

theorem agrees_sound (seen : List (Bool × Bool × Option Unit)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2.2 = some () → row.1 = true := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row held gave
  have same := (h.2 row held).symm.trans gave
  have found := gives_the_found _ _ _ same
  cases asked : row.1 with
  | true => rfl
  | false => simp [asked] at found

end Sigfactory.PasswordFinders
