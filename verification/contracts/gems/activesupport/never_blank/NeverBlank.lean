/- What blank? and present? give on numbers, times, dates, and zoned
   times, for every application.

   Each of the ten bodies is one literal and reads nothing, not even
   self: blank? is `false` and present? is `true` on Numeric, Time, Date,
   DateTime, and ActiveSupport::TimeWithZone. So each gives its literal
   whatever the receiver (`blank_is_its_literal`,
   `present_is_its_literal`), present? is the negation of blank?
   (`present_is_not_blank`), and no owner is blank (`never_blank`). Ruby
   decodes what the conformance saw and the written returns of one run. -/
namespace Sigfactory.NeverBlank

/-- The five classes the contract types. -/
inductive Owner where
  | numeric | time | date | dateTime | timeWithZone
  deriving DecidableEq, Repr

/-- The two literal bodies of an owner: blank? then present?. -/
def bodies : Owner → Bool × Bool
  | .numeric => (false, true)
  | .time => (false, true)
  | .date => (false, true)
  | .dateTime => (false, true)
  | .timeWithZone => (false, true)

/-- blank? on a receiver of the owner: the receiver is not read. -/
def blank (owner : Owner) (_receiver : α) : Bool := (bodies owner).1

/-- present? on a receiver of the owner. -/
def present (owner : Owner) (_receiver : α) : Bool := (bodies owner).2

theorem blank_is_its_literal (owner : Owner) (a b : α) : blank owner a = blank owner b := rfl

theorem present_is_its_literal (owner : Owner) (a b : α) : present owner a = present owner b := rfl

theorem present_is_not_blank (owner : Owner) (receiver : α) :
    present owner receiver = !blank owner receiver := by
  cases owner <;> rfl

theorem never_blank (owner : Owner) (receiver : α) : blank owner receiver = false := by
  cases owner <;> rfl

/-- The RBS literal type of a Bool. -/
def literal : Bool → String
  | true => "true"
  | false => "false"

/-- Every owner, in the order Ruby lists them. -/
def owners : List Owner := [.numeric, .time, .date, .dateTime, .timeWithZone]

/-- The checker `certify` asks about one run: for each owner, what
    blank? and present? gave, and the returns written for them. Every
    owner is there, and each row holds its two bodies. -/
def agrees (rows : List (Owner × (Bool × Bool) × (String × String))) : Bool :=
  owners.all (fun owner => rows.any (fun row => row.1 == owner)) &&
    rows.all (fun (owner, gave, written) =>
      gave == bodies owner && written == (literal (bodies owner).1, literal (bodies owner).2))

theorem agrees_sound (rows : List (Owner × (Bool × Bool) × (String × String))) (h : agrees rows = true) :
    ∀ row ∈ rows, row.2.1 = bodies row.1 ∧ row.2.2 = (literal (bodies row.1).1, literal (bodies row.1).2) := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true] at h
  intro row mem
  have := h.2 row mem
  simp only [beq_iff_eq] at this
  exact this

end Sigfactory.NeverBlank
