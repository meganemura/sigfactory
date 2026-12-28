/-
The Lean code of the chats "RBS × Lean" and the sigfactory case studies in docs/learn, in one file to try in a browser:
https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean

Put the cursor on a line to see what Lean says about it.
CI compiles this file, so the code that the chats show stays valid.
Each part is a small copy of a model under verification/, and names the file
it comes from. sigfactory's own theorems are in those files, not here.
-/

/-! ## Extra 1: what the writer of a belongs_to takes

From verification/contracts/gems/activerecord/association_writers/AssociationWriters.lean. -/

namespace Writer

-- A value as the writer tells it apart.
inductive Value where
  | empty                     -- nil
  | no                        -- false
  | object (ofClass : Bool)   -- is it of the class?

-- `none` stands for "it raised".
def replace : Value → Option Value
  | .object false => none
  | value => some value

-- What the type `(Customer | false)?` holds.
def Value.taken : Value → Bool
  | .empty => true
  | .no => true
  | .object ofClass => ofClass

theorem written_is_taken (value : Value)
    (back : (replace value).isSome = true) :
    value.taken = true := by
  cases value with
  | empty => rfl
  | no => rfl
  | object ofClass =>
    cases ofClass <;> simp_all [Value.taken, replace]

-- One name of `create!(customer: ..., note: ...)`: a belongs_to with its
-- value, or another name, whose writer comes back or raises.
inductive Attribute where
  | belongsTo (value : Value)
  | other (comesBack : Bool)

def Attribute.write : Attribute → Bool
  | .belongsTo value => (replace value).isSome
  | .other comesBack => comesBack

-- The writers run in turn, up to the first that raises.
def assign : List Attribute → Bool
  | [] => true
  | first :: rest => first.write && assign rest

theorem assigned_is_taken
    (attributes : List Attribute) (value : Value)
    (back : assign attributes = true)
    (given : .belongsTo value ∈ attributes) :
    value.taken = true := by
  induction attributes with
  | nil => cases given
  | cons first rest ih =>
    simp only [assign, Bool.and_eq_true] at back
    cases given with
    | head => exact written_is_taken value back.1
    | tail _ later => exact ih back.2 later

-- What a run of the real Rails gave, held to the model.
def agrees (seen : List (Value × Bool)) : Bool :=
  seen.all fun (value, back) =>
    back == (replace value).isSome

theorem what_we_saw : agrees [
    (.object true, true),     -- a Customer
    (.empty, true),           -- nil
    (.object false, false)]   -- a Coupon
    = true := by decide +kernel

-- With a wrong answer in the list, Lean refuses the theorem.
example : agrees [(.object false, true)] = false := by decide +kernel

end Writer

/-! ## Extra 2: take types back

From verification/lean/Withdrawal.lean, without its rules on wrappers. -/

namespace Removal

structure Row where
  name  : String
  needs : List String

def names (rows : List Row) := rows.map (·.name)

def step (rows : List Row) : List Row :=
  rows.filter fun r =>
    r.needs.all fun n => n ∈ names rows

-- Repeats `step` until nothing changes. Lean asks why this ends: each
-- round that changes the list makes it shorter.
def run (rows : List Row) : List Row :=
  if (step rows).length < rows.length
  then run (step rows)
  else rows
termination_by rows.length

def start : List Row := [
  { name := "crease", needs := ["fold"] },
  { name := "press",  needs := ["crease"] },
  { name := "left",   needs := ["right"] },
  { name := "right",  needs := ["left"] }]

#eval names (run start)

-- Each type of the list finds everything it needs in the list.
def Closed (rows : List Row) : Prop :=
  ∀ r ∈ rows, ∀ n ∈ r.needs, n ∈ names rows

theorem step_keeps (rows good : List Row)
    (from_rows : good ⊆ rows) (closed : Closed good) :
    good ⊆ step rows := by
  intro r hr
  simp only [step, List.mem_filter, List.all_eq_true, decide_eq_true_eq]
  exact ⟨from_rows hr, fun n hn => List.map_subset _ from_rows (closed r hr n hn)⟩

theorem step_same (rows : List Row) (same : ¬(step rows).length < rows.length) :
    step rows = rows := by
  have shorter := List.length_filter_le (fun r : Row => r.needs.all fun n => n ∈ names rows) rows
  apply List.filter_eq_self.mpr
  apply List.length_filter_eq_length_iff.mp
  simp only [step] at same
  omega

theorem step_sub (rows : List Row) : step rows ⊆ rows :=
  fun _ kept => (List.mem_filter.mp kept).1

-- The middle claim keeps out a row that nobody gave.
theorem run_is_greatest (rows : List Row) :
    Closed (run rows) ∧
    run rows ⊆ rows ∧
    ∀ good, good ⊆ rows → Closed good →
      good ⊆ run rows := by
  induction rows using run.induct with
  | case1 rows changed ih =>
    rw [run, ite_eq_left changed]
    exact ⟨ih.1, ih.2.1.trans (step_sub rows),
      fun good sub closed => ih.2.2 good (step_keeps rows good sub closed) closed⟩
  | case2 rows same =>
    rw [run, ite_eq_right same]
    refine ⟨?_, fun _ given => given, fun _ sub _ => sub⟩
    intro r hr n hn
    have kept := step_same rows same
    simp only [step, List.filter_eq_self, List.all_eq_true, decide_eq_true_eq] at kept
    exact kept r hr n hn

/-! ## Extra 3: check the answer

From `accepts` and `accepted` of the same file, and verification/lean/Emission.lean. -/

-- Somebody else, such as a Ruby program, gives `answer`. This looks at it.
def accepts (rows : List Row) (answer : List String) : Bool :=
  answer.all (· ∈ names (run rows)) &&
  (names (run rows)).all (· ∈ answer)

theorem accepted (rows : List Row) (answer : List String)
    (ok : accepts rows answer = true) :
    ∀ n, n ∈ answer ↔ n ∈ names (run rows) := by
  simp only [accepts, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at ok
  exact fun n => ⟨ok.1 n, ok.2 n⟩

#eval accepts start ["left", "right"]
#eval accepts start ["left", "right", "press"]
#eval accepts start []

end Removal

/-! ## Extra 4: a value that is only handed on

From verification/interface_parameters/HandedOn.lean, without its
`other` steps. -/

namespace HandOn

variable {V : Type}

inductive Body (V : Type) where
  | done                                    -- the end
  | stop                                    -- raise
  | hand (next : Body V)                    -- create!(name: name)
  | change (make : V → V) (next : Body V)   -- create!(name: name.to_s)
  | choose (way : V → Bool) (yes no : Body V)

-- The values that a run hands to the callee.
def handed : Body V → V → List V
  | .done, _ => []
  | .stop, _ => []
  | .hand next, v => v :: handed next v
  | .change make next, v => make v :: handed next v
  | .choose way yes no, v => if way v then handed yes v else handed no v

-- Whether a run ends without an exception of its own.
def ends : Body V → V → Bool
  | .done, _ => true
  | .stop, _ => false
  | .hand next, v => ends next v
  | .change _ next, v => ends next v
  | .choose way yes no, v => if way v then ends yes v else ends no v

-- Read from the text: after the first time, the value or nothing.
def only : Body V → Bool
  | .done => true
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .choose _ yes no => only yes && only no

-- Read from the text: every way that ends hands the value on as it is.
def always : Body V → Bool
  | .done => false
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .choose _ yes no => always yes && always no

theorem only_the_value (body : Body V) (h : only body = true) (v : V) :
    ∀ w ∈ handed body v, w = v := by
  induction body with
  | done => simp [handed]
  | stop => simp [handed]
  | hand next ih => simpa [handed] using ih (by simpa [only] using h)
  | change make next _ => simp [only] at h
  | choose way yes no ihYes ihNo =>
    simp only [only, Bool.and_eq_true] at h
    simp only [handed]
    split
    · exact ihYes h.1
    · exact ihNo h.2

-- T is what the callee takes.
theorem same_as_the_callee
    (T : V → Prop) (body : Body V)
    (h : always body = true) (v : V)
    (ended : ends body v = true) :
    (∀ w ∈ handed body v, T w) ↔ T v := by
  induction body with
  | done => simp [always] at h
  | stop => simp [ends] at ended
  | hand next _ =>
    have same := only_the_value next (by simpa [always] using h) v
    constructor
    · intro all; exact all v (by simp [handed])
    · intro taken w found
      simp only [handed, List.mem_cons] at found
      cases found with
      | inl here => exact here ▸ taken
      | inr later => exact same w later ▸ taken
  | change make next _ => simp [always] at h
  | choose way yes no ihYes ihNo =>
    simp only [always, Bool.and_eq_true] at h
    simp only [ends] at ended
    simp only [handed]
    split
    · rename_i taken; exact ihYes h.1 (by simpa [taken] using ended)
    · rename_i taken; exact ihNo h.2 (by simpa [taken] using ended)

-- Where the value is changed on the way, the claim is false: the callee
-- takes only `true`, the caller passes `false`, and nothing is refused.
example :
    let T := fun v : Bool => v = true
    let body : Body Bool := .change (fun _ => true) .done
    (∀ w ∈ handed body false, T w) ∧ ¬ T false := by
  simp [handed]

end HandOn

/-! ## Extra 5: your own code

A very small copy of verification/lean/CoreRuby.lean: one variable of one
object, and four forms of code. -/

namespace Core

inductive Kind where
  | int | str | nil
  deriving DecidableEq, Repr

inductive Code where
  | write (kind : Kind)       -- @used = 0
  | both (first next : Code)  -- one after the other
  | either (yes no : Code)    -- if ... else ... end
  | anything                  -- eval(text)

-- `Runs code before after`: a run may find `before` in
-- the variable, and leave `after` there.
inductive Runs : Code → Kind → Kind → Prop where
  | write : Runs (.write kind) before kind
  | both : Runs a before mid → Runs b mid after →
      Runs (.both a b) before after
  | yes : Runs a before after →
      Runs (.either a b) before after
  | no : Runs b before after →
      Runs (.either a b) before after
  | anything : Runs .anything before after

-- The rule: collect what is written, and give up at `anything`.
def kinds : Code → Option (List Kind)
  | .write kind => some [kind]
  | .both a b => do return (← kinds a) ++ (← kinds b)
  | .either a b => do return (← kinds a) ++ (← kinds b)
  | .anything => none

#eval kinds (.both (.write .int) (.write .str))
#eval kinds (.both (.write .int) .anything)

theorem kinds_hold (code : Code) (found : List Kind)
    (typed : kinds code = some found)
    (run : Runs code before after) :
    after ∈ found := by
  induction run generalizing found with
  | write => simp [← Option.some.inj typed]
  | both _ _ _ ih =>
    simp only [kinds, Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def, Option.some.injEq] at typed
    obtain ⟨xs, _, ys, right, rfl⟩ := typed
    exact List.mem_append_right _ (ih ys right)
  | yes _ ih =>
    simp only [kinds, Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def, Option.some.injEq] at typed
    obtain ⟨xs, left, ys, _, rfl⟩ := typed
    exact List.mem_append_left _ (ih xs left)
  | no _ ih =>
    simp only [kinds, Option.bind_eq_bind, Option.bind_eq_some_iff, Option.pure_def, Option.some.injEq] at typed
    obtain ⟨xs, _, ys, right, rfl⟩ := typed
    exact List.mem_append_right _ (ih ys right)
  | anything => simp [kinds] at typed

end Core

/-! ## Extra 6: what a proof rests on -/

#print axioms Writer.assigned_is_taken
#print axioms Removal.run_is_greatest
#print axioms HandOn.same_as_the_callee
#print axioms Core.kinds_hold

/-! ## RBS × Lean: One choice, adapted from verification/lean/BranchReturn.lean. -/
namespace Badge

inductive Kind where
  | text | absent | number

def pick (paid : Bool) (yes no : Kind) : Kind :=
  if paid then yes else no

def Fits (k : Kind) : Prop :=
  k = .text ∨ k = .absent

theorem eitherBranch (b : Bool) (x y : Kind) :
    pick b x y = x ∨ pick b x y = y := by
  cases b
  · exact Or.inr rfl
  · exact Or.inl rfl

theorem twoTexts (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · exact Or.inl (left.trans hx)
  · exact Or.inl (right.trans hy)

theorem bothFit (b : Bool) (x y : Kind)
    (hx : Fits x) (hy : Fits y) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · rw [left]
    exact hx
  · rw [right]
    exact hy

theorem captionFits (b : Bool) :
    Fits (pick b .text .absent) := by
  exact bothFit b .text .absent
    (Or.inl rfl) (Or.inr rfl)

example (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) :=
  bothFit b x y (Or.inl hx) (Or.inl hy)

example : ¬ Fits (pick false .text .number) := by
  intro h
  rcases h with h | h <;> cases h

#print axioms captionFits

def paidOnly (b : Bool) (result : Kind) : Prop :=
  result = .text ↔ b = true

example (b : Bool) : paidOnly b (pick b .text .absent) := by
  cases b <;> simp [paidOnly, pick]

example : ¬ paidOnly false (pick false .absent .text) := by
  simp [paidOnly, pick]

end Badge
