import ComparisonEffect
namespace Sigfactory.AttributeRead
open ControllerRenders FallbackEffects ComparisonUse ComparisonEffect

-- Abstract numeric payloads. Missing is not a loaded NULL.
inductive Cell where
  | missing
  | null
  | number (id : Nat)
  deriving DecidableEq

structure Row where
  cell : Cell
  accessed : Bool
  deriving DecidableEq

inductive Edit where
  | loadBase (id : Nat) -- projected NOT NULL column, faithful cast
  | omit
  | substitute (v : Cell)
  | assign (v : Cell)
  | clearDirty
  | access

def update (r : Row) : Edit → Row
  | .loadBase id => ⟨.number id, false⟩
  | .omit => ⟨.missing, false⟩
  | .substitute c | .assign c => ⟨c, false⟩
  | .clearDirty => { r with accessed := false }
  | .access => { r with accessed := r.cell != .missing }

def present : Cell → Bool
  | .number _ => true
  | _ => false

def track (known : Bool) : Edit → Bool
  | .loadBase _ => true
  | .omit => false
  | .substitute c | .assign c => present c
  | .clearDirty | .access => known

theorem history (r : Row) (edits : List Edit) :
    present (edits.foldl update r).cell = edits.foldl track (present r.cell) := by
  induction edits generalizing r with
  | nil => rfl
  | cons e es ih =>
    simp only [List.foldl_cons, ih]
    cases e <;> rfl

def state (watch accessed : Bool) : Nat := if watch && accessed then 1 else 0

def read (watch : Bool) (r : Row) : Obs :=
  match r.cell with
  | .missing => ⟨.raises, state watch r.accessed, []⟩
  | .null => direct .nil_ (state watch true)
  | .number id => direct (.other id) (state watch true)

def agrees (watch : Bool) (r : Row) :=
  observe true (ordinary (read watch r)) =
    observe true (direct .nil_ (state watch r.accessed))

theorem exact (watch : Bool) (r : Row) :
    agrees watch r ↔ present r.cell = true ∧ (watch = false ∨ r.accessed = true) := by
  unfold agrees
  rw [testExact]
  obtain ⟨c, a⟩ := r
  cases c <;> cases a <;> cases watch <;> simp [present, read, direct, state]

theorem afterEdits (watch : Bool) (r : Row) (es : List Edit) :
    agrees watch (es.foldl update r) ↔ es.foldl track (present r.cell) = true ∧
      (watch = false ∨ (es.foldl update r).accessed = true) := by
  rw [exact, history]

#print axioms exact
#print axioms afterEdits

-- A fresh projection can still be lazy. Inspecting accessed_fields
-- before the comparison can itself materialize the attribute.
def firstRead (materialized watch : Bool) (c : Cell) : Obs :=
  match materialized, c with
  | false, .null => direct .nil_ 0
  | _, _ => read watch ⟨c, false⟩

theorem firstExact (materialized watch : Bool) (c : Cell) :
    observe true (ordinary (firstRead materialized watch c)) =
      observe true (direct .nil_ 0) ↔ present c = true ∧ watch = false := by
  rw [testExact]
  cases c <;> cases materialized <;> cases watch <;>
    simp [firstRead, read, direct, state, present]

#print axioms firstExact
end Sigfactory.AttributeRead
