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

-- Stable projection, no writes. A missing read must be rescued to continue.
inductive Event where
  | probe
  | getter

structure Flags where
  inspected : Bool
  marked : Bool

def step (c : Cell) (s : Flags) : Event → Flags
  | .probe => { s with inspected := true }
  | .getter => { s with marked := (firstRead s.inspected true c).state == 1 }

def run (c : Cell) (es : List Event) := es.foldl (step c) ⟨false, false⟩

theorem numericMark (n : Nat) (es : List Event) :
    (run (.number n) es).marked = true ↔ .getter ∈ es := by
  suffices ∀ s : Flags, (es.foldl (step (.number n)) s).marked = true ↔
      s.marked = true ∨ .getter ∈ es by
    simpa [run] using this ⟨false, false⟩
  induction es with
  | nil => simp
  | cons e es ih =>
    intro s
    obtain ⟨i, m⟩ := s
    cases e <;> cases i <;> simp [ih, step, firstRead, read, direct, state]

theorem lazyNull (n : Nat) :
    (run .null (List.replicate n .getter)) = ⟨false, false⟩ := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ]
    exact ih

def nextRead (c : Cell) (es : List Event) (watch : Bool) :=
  firstRead (run c es).inspected watch c

theorem prefixExact (c : Cell) (es : List Event) (watch : Bool) :
    observe true (ordinary (nextRead c es watch)) =
      observe true (direct .nil_ (state watch (run c es).marked)) ↔
    present c = true ∧ (watch = false ∨ .getter ∈ es) := by
  rw [testExact]
  unfold nextRead
  cases c with
  | number n =>
    rw [← numericMark n es]
    generalize run (.number n) es = s
    obtain ⟨i, m⟩ := s
    cases i <;> cases m <;> cases watch <;> simp [firstRead, read, direct, present, state]
  | null | missing =>
    cases h : (run _ es).inspected <;> simp [firstRead, read, direct, present]

#print axioms prefixExact
#print axioms lazyNull

-- Project away only events known to preserve both payload and mark.
def lastRead (prior : Bool) : List Edit → Bool
  | [] => prior
  | .access :: rest => lastRead true rest
  | _ :: rest => lastRead false rest

theorem markWhenPresent (r : Row) (es : List Edit)
    (h : present (es.foldl update r).cell = true) :
    (es.foldl update r).accessed = lastRead r.accessed es := by
  induction es generalizing r with
  | nil => rfl
  | cons e es ih =>
    cases e <;> simp only [List.foldl_cons, lastRead] at *
    all_goals try exact ih _ h
    rw [ih _ h]
    cases es with
    | cons e es => cases e <;> rfl
    | nil =>
      cases r with
      | mk c a => cases c <;> first | rfl | contradiction

theorem reuseExact (r : Row) (es : List Edit) :
    agrees true (es.foldl update r) ↔
      es.foldl track (present r.cell) = true ∧ lastRead r.accessed es = true := by
  rw [exact, history]
  by_cases h : es.foldl track (present r.cell) = true
  · simp [h, markWhenPresent r es ((history r es).trans h)]
  · simp [h]

#print axioms reuseExact

-- Restricted clean numeric fixture. Dirty inspection can read a user
-- assignment even when the assigned value compares equal to the original.
inductive Action where
  | getter | same | dirty | clear | reload | save | other

def project (n : Nat) (pending : Bool) : List Action → List Edit
  | [] => []
  | .getter :: xs => .access :: project n pending xs
  | .same :: xs => .assign (.number n) :: project n true xs
  | .dirty :: xs => (if pending then [.access] else []) ++ project n pending xs
  | .clear :: xs | .save :: xs => .clearDirty :: project n false xs
  | .reload :: xs => .loadBase n :: project n false xs
  | .other :: xs => project n pending xs

theorem stable (n : Nat) (pending : Bool) (xs : List Action) :
    (project n pending xs).foldl track true = true := by
  induction xs generalizing pending with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> cases pending <;> simp [project, track, present, ih]

theorem cleanExact (n : Nat) (xs : List Action) :
    agrees true ((project n false xs).foldl update ⟨.number n, false⟩) ↔
      lastRead false (project n false xs) = true := by
  rw [reuseExact]
  simp [present, stable]

#guard lastRead false (project 7 false [.same, .dirty])
#guard !lastRead false (project 7 false [.getter, .same])
#guard !lastRead false (project 7 false [.same, .clear, .dirty])
#print axioms cleanExact

-- Each preceding field supplies its dirty verdict. A short-circuit
-- suppresses the target check, including its possible access mark.
def scan (pending marked : Bool) : List Bool → Bool
  | [] => marked || pending
  | dirty :: rest => if dirty then marked else scan pending marked rest

theorem scanExact (pending marked : Bool) (before : List Bool) :
    scan pending marked before = true ↔
      marked = true ∨ (pending = true ∧ true ∉ before) := by
  induction before with
  | nil => simp [scan]
  | cons d ds ih => cases d <;> simp [scan, ih]

theorem skipAfterScan (n : Nat) (pending marked : Bool) (before : List Bool) :
    agrees true ⟨.number n, scan pending marked before⟩ ↔
      marked = true ∨ (pending = true ∧ true ∉ before) := by
  rw [exact]
  simp [present, scanExact]


#print axioms skipAfterScan
theorem reorderDiff (pending marked : Bool) (a b : List Bool) :
    scan pending marked a ≠ scan pending marked b ↔
      marked = false ∧ pending = true ∧ ¬ (true ∈ a ↔ true ∈ b) := by
  have ha := scanExact pending marked a
  have hb := scanExact pending marked b
  grind

#print axioms reorderDiff

-- A caller branching on accessed_fields.include? can see the mark.
-- An unconditional numeric getter before the branch erases this difference.
def callerMark (reread pending marked : Bool) (before : List Bool) :=
  reread || scan pending marked before

theorem callerDiff (reread pending marked : Bool) (a b : List Bool) :
    callerMark reread pending marked a ≠ callerMark reread pending marked b ↔
      reread = false ∧ marked = false ∧ pending = true ∧ ¬ (true ∈ a ↔ true ∈ b) := by
  cases reread <;> simp [callerMark, reorderDiff]

#print axioms callerDiff

-- Distinct first assignments, in insertion order. Each flag records
-- whether scan reached that setter. Remaining fields follow projection order.
def visible (reread : Bool) (writes : List (Nat × Bool)) (remaining : List Nat) :=
  (writes.filter (fun w => reread || w.2)).map Prod.fst ++
    if reread then remaining else []

theorem visiblePerm (reread : Bool) (a b : List (Nat × Bool)) (rest : List Nat)
    (h : a.Perm b) : (visible reread a rest).Perm (visible reread b rest) := by
  exact ((h.filter _).map _).append_right _

theorem fullExact (a b : List (Nat × Bool)) (rest : List Nat) :
    visible true a rest = visible true b rest ↔ a.map Prod.fst = b.map Prod.fst := by
  simp [visible, List.filter_eq_self.mpr]

theorem swapExact (r : Bool) (x y : Nat × Bool) (suffix : List (Nat × Bool))
    (rest : List Nat) (distinct : x.1 ≠ y.1) :
    (visible r (x :: y :: suffix) rest).head? ≠
      (visible r (y :: x :: suffix) rest).head? ↔
      r = true ∨ (x.2 = true ∧ y.2 = true) := by
  obtain ⟨i, a⟩ := x
  obtain ⟨j, b⟩ := y
  change i ≠ j at distinct
  cases r <;> cases a <;> cases b <;> simp [visible, distinct]

#print axioms visiblePerm
#print axioms fullExact
#print axioms swapExact
end Sigfactory.AttributeRead
