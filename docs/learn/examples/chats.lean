/-
The Lean code of the chats in docs/learn, in one file to try in a browser:
https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fchats.lean

Put the cursor on a line to see what Lean says about it.
CI compiles this file, so the code that the chats show stays valid.
The real theorem on types that rest on each other is in
verification/lean/Withdrawal.lean. `step` here is a small copy of it.
-/

/-! ## A test and a proof -/

def discounted (price off : Nat) : Nat :=
  price - off

#eval discounted 500 100

-- One test, as a theorem.
theorem one_case : discounted 500 100 < 500 := by
  decide

-- "Always lower" is false: a coupon of 0 leaves the price as it is.
-- Write `theorem always_lower (price off : Nat) : discounted price off < price`
-- and try to prove it: Lean refuses.
example : ¬ (discounted 500 0 < 500) := by
  decide

-- What does hold for every price and every coupon.
theorem never_higher (price off : Nat) :
    discounted price off ≤ price := by
  unfold discounted
  omega

/-! ## Reading a theorem -/

theorem lower (price off : Nat)
    (some_price : 0 < price)
    (some_off : 0 < off) :
    discounted price off < price := by
  unfold discounted
  omega

-- A type by its name, with the names of the types it needs.
structure Row where
  name  : String
  needs : List String

def names (rows : List Row) := rows.map (·.name)

-- Keeps the types that find everything they need in the list.
def step (rows : List Row) : List Row :=
  rows.filter fun r =>
    r.needs.all fun n => n ∈ names rows

def start : List Row := [
  { name := "gift_params", needs := ["params"] },
  { name := "red_gift",    needs := ["gift_params"] },
  { name := "page_title",  needs := ["shop_name"] },
  { name := "shop_name",   needs := [] }]

#eval names (step start)
#eval names (step (step start))
#eval names (step (step (step start)))

-- Nothing is kept that should go.
theorem nothing_left_over (rows : List Row)
    (done : step rows = rows) :
    ∀ r ∈ rows, ∀ n ∈ r.needs,
      n ∈ names rows := by
  simpa [step] using done

-- Nothing goes that could stay.
theorem nothing_lost (rows good : List Row)
    (from_rows : good ⊆ rows)
    (stands : ∀ r ∈ good, ∀ n ∈ r.needs, n ∈ names good) :
    good ⊆ step rows := by
  intro r hr
  simp only [step, List.mem_filter, List.all_eq_true, decide_eq_true_eq]
  exact ⟨from_rows hr, fun n hn => List.map_subset _ from_rows (stands r hr n hn)⟩

/-! ## The model and the real thing -/

-- What `present?` of a Rails record gives: its Ruby body is the literal `true`.
-- The contract is in verification/contracts/gems/activerecord/record_presence.
variable {Rec : Type}

def present (_record : Rec) : Bool := true

theorem present_is_true (record : Rec) :
    present record = true := rfl

-- `Nat` has no numbers below 0, so this holds here. In Ruby, 100 - 300 is -200.
theorem never_negative (price off : Nat) :
    0 ≤ discounted price off := by
  unfold discounted
  omega

#eval discounted 100 300
