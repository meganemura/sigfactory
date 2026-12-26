import Promises

/- Conditions for using a test alongside a program. The observations below
   are logical witnesses. No type is inferred from a recorded execution. -/
namespace Sigfactory.PairedEvidence

variable {α : Type}

-- Even granting that every example is a possible application input,
-- any class allowed by the upper bound can still occur. The upper bound
-- itself is a possible set of inputs in this abstraction.
theorem between {witness allowed : α → Prop}
    (compatible : ∀ x, witness x → allowed x) (wanted : α → Prop) :
    (∀ possible : α → Prop, (∀ x, witness x → possible x) →
      (∀ x, possible x → allowed x) → ∀ x, possible x → wanted x) ↔
    (∀ x, allowed x → wanted x) :=
  ⟨fun h => h allowed compatible (fun _ hx => hx),
   fun h _ _ upper x hx => h x (upper x hx)⟩

#print axioms between

-- A test need not classify every exit. Some exits (for example nil)
-- have a type already. On the remaining branch a shared choice, such
-- as an immutable configuration flag, may fix the result. Only forward
-- preservation of membership is needed, even for different subclasses.
theorem branch {known chosen asserted wanted actual : α → Prop}
    (exits : ∀ x, actual x → known x ∨ chosen x)
    (passed : ∃ y, (known y ∨ chosen y) ∧ asserted y)
    (excludes : ∀ y, asserted y → ¬ known y)
    (honest : ∀ y, chosen y → asserted y → wanted y)
    (stable : ∀ y, chosen y → asserted y → wanted y →
      ∀ x, actual x → chosen x → wanted x) :
    ∀ x, actual x → known x ∨ wanted x := by
  obtain ⟨y, route, yes⟩ := passed
  have selected := route.resolve_left (excludes y yes)
  exact fun x hx => (exits x hx).imp_right (stable y selected yes (honest y selected yes) x hx)

#print axioms branch

-- If the asserted result could come from the known branch, even
-- a uniform other branch can return an entirely different value.
example :
    let known := fun b : Bool => b = true
    let chosen := fun b : Bool => b = false
    let wanted := known
    (∀ b, known b ∨ chosen b) ∧
    (∃ b, (known b ∨ chosen b) ∧ wanted b) ∧
    (∀ x y, chosen x → chosen y → x = y) ∧
    ¬ (∀ b, known b ∨ wanted b) := by decide

-- Observations at one program point may be classes, or whole tuples
-- if the promised type relates several values. No correspondence of
-- entire runs, or reverse inclusion of the observations, is necessary.
def Covers (source target : α → Prop) :=
  ∀ x, target x → source x

theorem transfer_iff (source target : α → Prop) :
    (∀ ty : α → Prop, (∀ x, source x → ty x) → ∀ x, target x → ty x) ↔
      Covers source target :=
  ⟨fun h => h source (fun _ hx => hx), fun h _ typed x hx => typed x (h x hx)⟩

#print axioms transfer_iff

-- Projecting out calls made only by tests can improve a bound strictly.
-- A test that changes dispatch or leaves shared state behind can also
-- change the production observations, in which case coverage needs a
-- separate proof.
example :
    let app := fun b : Bool => b = true
    let both := fun _ : Bool => True
    Covers both app ∧ ¬ Covers app both :=
  ⟨fun _ _ => trivial, fun h => Bool.false_ne_true (h false trivial)⟩

open Promises

-- One world fixes both the implementation and the test outcomes.
-- A test may cover a whole class of violations. It need not execute
-- the identical event. Conversely, an unexecuted assertion, a rescued
-- failure or a stub returning a different value cannot justify exposes.
variable {p : Program} {pr : Promises} {Test : Type}

theorem monitored {trace : List Event} (ord : ordered p = true)
    (run : Did p trace) (remaining : Leak → Prop)
    (suite : List Test) (passes : Test → Prop)
    (exposes : ∀ before e after, trace = before ++ e :: after →
      AllKeep p pr before → e.place ∈ leaks p pr → ¬ Keeps p pr e →
      remaining e.place ∨ ∃ t ∈ suite, ¬ passes t)
    (green : ∀ t ∈ suite, passes t)
    (openRows : ∀ before e after, trace = before ++ e :: after →
      AllKeep p pr before → e.place ∈ leaks p pr → remaining e.place → Keeps p pr e) :
    AllKeep p pr trace := by
  have aux : ∀ before rest, trace = before ++ rest → AllKeep p pr before →
      Blamed p pr (leaks p pr) rest → AllKeep p pr rest := by
    intro before rest
    induction rest generalizing before with
    | nil => simp [AllKeep]
    | cons e rest ih =>
      intro eq kept blame
      rcases blame with ⟨ok, tail⟩ | ⟨bad, listed⟩
      · have next : AllKeep p pr (before ++ [e]) := by
          exact allKeep_append.mpr ⟨kept, by simpa [AllKeep] using ok⟩
        have later := ih (before ++ [e]) (by simpa using eq) next tail
        simpa [AllKeep] using And.intro ok later
      · rcases exposes before e rest eq kept listed bad with h | ⟨t, mem, fails⟩
        · exact absurd (openRows before e rest eq kept listed h) bad
        · exact absurd (green t mem) fails
  exact aux [] trace rfl (by simp [AllKeep]) (did_blamed ord run)

#print axioms monitored

-- Recover the original listed-place guarantee with no tests at all.
theorem allListed {trace : List Event} (ord : ordered p = true)
    (run : Did p trace)
    (watched : ∀ e ∈ trace, e.place ∈ leaks p pr → Keeps p pr e) :
    AllKeep p pr trace :=
  monitored ord run (fun _ => True) ([] : List Unit) (fun _ => True)
    (fun _ _ _ _ _ _ _ => Or.inl trivial) (fun _ _ => trivial)
    (fun _ e _ eq _ listed _ => watched e (by simp [eq]) listed)

#print axioms allListed

-- A successful mutation check establishes one detection. Even if each
-- tested input would detect its own violation, a finite suite cannot
-- exclude an arbitrary bad input in an unbounded domain.
theorem missed (suite : List Nat) :
    ∃ good : Nat → Prop, (∀ n ∈ suite, good n) ∧ ∃ n, ¬ good n := by
  have bound : ∃ b, ∀ n ∈ suite, n < b := by
    induction suite with
    | nil => exact ⟨0, by simp⟩
    | cons x xs ih =>
      obtain ⟨b, h⟩ := ih
      refine ⟨max (x + 1) b, ?_⟩
      intro n mem
      rcases List.mem_cons.mp mem with rfl | m
      · exact Nat.le_max_left _ _
      · exact Nat.lt_of_lt_of_le (h n m) (Nat.le_max_right _ _)
  obtain ⟨b, h⟩ := bound
  exact ⟨(· < b), h, b, Nat.lt_irrefl b⟩

#print axioms missed

end Sigfactory.PairedEvidence
