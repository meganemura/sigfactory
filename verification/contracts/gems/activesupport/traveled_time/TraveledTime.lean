/- What `travel_to`, `travel`, `freeze_time`, and `travel_back` do to the
   clock of a test, with a block and without, for every distance.

   The clock runs, or it stands some days away from the real time. With a
   block the call sets it, runs the block, sets it back, and gives the
   block's value. Without one it stays until something sets it back, and the
   call gives nil. Ruby decodes what one run saw. -/
namespace Sigfactory.TraveledTime

inductive Clock where
  | real
  | stands (days : Int)
  deriving DecidableEq

inductive Call where
  | to (days : Int)
  | by (days : Int)
  | freeze
  | back

inductive Gave where
  | value
  | nothing
  | raised
  deriving DecidableEq

/-- The days between what `Time.now` shows and the real time. -/
def Clock.ahead : Clock → Int
  | .real => 0
  | .stands days => days

/-- Where a call sets the clock. `freeze_time` stops it where it is, and
    `travel` counts from there. -/
def target (clock : Clock) : Call → Clock
  | .to days => .stands days
  | .by days => .stands (clock.ahead + days)
  | .freeze => .stands clock.ahead
  | .back => .real

/-- The clock inside the block, where one ran; the clock after the call;
    and what the call gave. `inBlock` says that the block of an earlier call
    is still running. -/
def run (clock : Clock) (inBlock : Bool) (call : Call) (block : Bool) : Option Clock × Clock × Gave :=
  if block then
    if inBlock then (none, clock, .raised) else (some (target clock call), clock, .value)
  else (none, target clock call, .nothing)

/-- With a block the clock is where it was, whether the block ran or not. -/
theorem a_block_leaves_the_clock (clock : Clock) (inBlock : Bool) (call : Call) : (run clock inBlock call true).2.1 = clock := by
  cases inBlock <;> rfl

/-- The call gives the value of its block exactly where the block ran. -/
theorem gives_the_blocks_value (clock : Clock) (inBlock : Bool) (call : Call) (block : Bool) :
    (run clock inBlock call block).2.2 = .value ↔ (run clock inBlock call block).1.isSome = true := by
  cases inBlock <;> cases block <;> simp [run]

/-- `freeze_time` is `travel` by nothing. -/
theorem freeze_is_travel_by_nothing (clock : Clock) (inBlock block : Bool) : run clock inBlock .freeze block = run clock inBlock (.by 0) block := by
  simp [run, target]

/-- Without a block two calls add up, until `travel_back`. -/
theorem travel_adds_up (clock : Clock) (first second : Int) :
    (run (run clock false (.by first) false).2.1 false (.by second) false).2.1 = (run clock false (.by (first + second)) false).2.1 := by
  simp [run, target, Clock.ahead, Int.add_assoc]

/-- What the conformance saw: the clock at the start, whether a block was
    running, the call, whether it had a block, and what came of it. -/
def agrees (seen : List (Clock × Bool × Call × Bool × Option Clock × Clock × Gave)) (signature : String) : Bool :=
  signature == "[A] (untyped, ?with_usec: untyped) ?{ () -> A } -> A?" &&
  (!seen.isEmpty && seen.all fun row => decide (row.2.2.2.2 = run row.1 row.2.1 row.2.2.1 row.2.2.2.1))

theorem agrees_sound (seen : List (Clock × Bool × Call × Bool × Option Clock × Clock × Gave)) (signature : String) (h : agrees seen signature = true) :
    ∀ row ∈ seen, row.2.2.2.2 = run row.1 row.2.1 row.2.2.1 row.2.2.2.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2.2

end Sigfactory.TraveledTime
