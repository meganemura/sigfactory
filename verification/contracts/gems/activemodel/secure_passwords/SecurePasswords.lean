/- What `authenticate` gives, and when a record with has_secure_password is
   valid, for every run of assignments, over any digest that tells the text
   it was made of from every other one.

   An assignment of nil takes the digest away, an empty text changes
   nothing, and any other text makes a new digest. Ruby decodes what one
   run saw. -/
namespace Sigfactory.SecurePasswords

/-- The texts of the conformance: one, another, the empty one, and one of
    more than 72 bytes that is not blank. -/
inductive Text where
  | right
  | wrong
  | empty
  | long
  deriving DecidableEq

/-- A record: the text that its digest was made of, and the text that
    `password` still holds in memory. -/
structure Record where
  digest : Option Text
  password : Option Text
  deriving DecidableEq

def assign (record : Record) : Option Text → Record
  | none => ⟨none, none⟩
  | some .empty => record
  | some text => ⟨some text, some text⟩

/-- Whether `authenticate` gives the record; else it gives false. -/
def lets (record : Record) (text : Text) : Bool := decide (record.digest = some text)

/-- What the checks of has_secure_password say, with no other validation. -/
def valid (record : Record) (confirmation : Option Text) : Bool :=
  record.digest.isSome && decide (record.password ≠ some .long) &&
  (record.password.isNone || confirmation.isNone || decide (confirmation = record.password))

def new : Record := ⟨none, none⟩

/-- An empty text lets nobody in, whatever was assigned. -/
theorem an_empty_text_lets_nobody_in (given : List (Option Text)) : lets (given.foldl assign new) .empty = false := by
  have kept : ∀ (given : List (Option Text)) (record : Record), record.digest ≠ some .empty → (given.foldl assign record).digest ≠ some .empty := by
    intro given
    induction given with
    | nil => intro _ h; exact h
    | cons text rest ih =>
      intro record h
      refine ih _ ?_
      cases text with
      | none => simp [assign]
      | some text => cases text <;> simp [assign, h]
  exact decide_eq_false (kept given new (by simp [new]))

/-- After an assignment of a text that is not empty, that text lets one in,
    and no other. -/
theorem the_last_password_counts (record : Record) (text other : Text) (h : text ≠ .empty) :
    lets (assign record (some text)) other = decide (other = text) := by
  cases text <;> cases other <;> simp_all [lets, assign]

/-- At most one text lets one in. -/
theorem one_password (record : Record) (first second : Text) (one : lets record first = true) (two : lets record second = true) : first = second := by
  simp only [lets, decide_eq_true_eq] at one two
  exact Option.some.inj (one.symm.trans two)

/-- A record that is valid has a password. -/
theorem valid_has_a_password (record : Record) (confirmation : Option Text) (h : valid record confirmation = true) : record.digest.isSome = true := by
  simp only [valid, Bool.and_eq_true] at h
  exact h.1.1

/-- What the conformance saw: what was assigned, the confirmation, whether
    each of three texts let one in, and whether the record was valid. -/
def agrees (seen : List (List (Option Text) × Option Text × List Bool × Bool)) : Bool :=
  !seen.isEmpty && seen.all fun row =>
    let record := row.1.foldl assign new
    decide (row.2.2 = ([.right, .wrong, .empty].map (lets record), valid record row.2.1))

theorem agrees_sound (seen : List (List (Option Text) × Option Text × List Bool × Bool)) (h : agrees seen = true) :
    ∀ row ∈ seen, row.2.2 = ([.right, .wrong, .empty].map (lets (row.1.foldl assign new)), valid (row.1.foldl assign new) row.2.1) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

/-- What `has_secure_password` defines for `password`, beside what it
    defines for another attribute under that name. -/
def aliased (password other : List String) : Bool := !other.isEmpty && decide (password = "authenticate" :: other)

end Sigfactory.SecurePasswords
