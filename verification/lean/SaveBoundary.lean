namespace Sigfactory.SaveBoundary

-- Three snapshots for a persisted scalar with no external writers.
structure State (α : Type) where
  previous : α
  stored : α
  current : α

variable {α : Type} [DecidableEq α]

-- None means omitted. Explicit SQL NULL is some none for nullable α.
def accepts (constraint : Option α) (v : α) : Bool :=
  constraint.all (· == v)

def matchesPair (src dst : Option α) (a b : α) : Bool :=
  a != b && accepts src a && accepts dst b

def observe (src dst : Option α) (s : State α) : Bool × Bool :=
  (matchesPair src dst s.previous s.stored, matchesPair src dst s.stored s.current)

def save (s : State α) : State α := ⟨s.stored, s.current, s.current⟩

theorem transfer (src dst : Option α) (s : State α) :
    observe src dst (save s) = ((observe src dst s).2, false) := by
  simp [observe, save, matchesPair]

theorem assign (src dst : Option α) (s : State α) (v : α) :
    (observe src dst {s with current := v}).1 = (observe src dst s).1 := rfl

theorem extraSave (src dst : Option α) (s : State α) :
    observe src dst (save (save s)) ≠ observe src dst (save s) ↔
      s.stored ≠ s.current ∧ accepts src s.stored = true ∧ accepts dst s.current = true := by
  rw [transfer, transfer]
  simp [observe, matchesPair]

-- The additional save loses evidence until a later successful save or reload.
theorem afterWrite (src dst : Option α) (s : State α) (v : α) :
    observe src dst {save (save s) with current := v} ≠
      observe src dst {save s with current := v} ↔
        (observe src dst s).2 = true := by
  simp [observe, save, matchesPair, and_assoc]

omit [DecidableEq α] in
theorem converge (s : State α) (v : α) :
    save {save (save s) with current := v} = save {save s with current := v} := rfl

#print axioms extraSave
#print axioms afterWrite

-- One enrolled instance, two successful saves and one commit notification.
-- A final in-memory assignment need not itself be persisted.
def trace (src dst : Option α) (s : State α) (next tail : α) : List (Bool × Bool) :=
  let first := save s
  let second := { first with current := next }
  let last := save second
  [observe src dst s, observe src dst first, observe src dst second,
   observe src dst last, observe src dst {last with current := tail}]

def firings (src dst : Option α) (s : State α) (next tail : α) : Nat × Nat :=
  let t := trace src dst s next tail
  (([t[1]!.1, t[3]!.1].count true), [t[4]!.1].count true)

theorem phaseDiff (src dst : Option α) (s : State α) (next tail : α) :
    (firings src dst s next tail).1 ≠ (firings src dst s next tail).2 ↔
      (observe src dst s).2 = true := by
  have h (x y : Bool) : [x, y].count true ≠ [y].count true ↔ x = true := by
    cases x <;> cases y <;> decide
  exact h (matchesPair src dst s.stored s.current) (matchesPair src dst s.current next)

theorem commitView (src dst : Option α) (s : State α) (next tail : α) :
    (trace src dst s next tail)[4]! =
      (matchesPair src dst s.current next, matchesPair src dst next tail) := rfl

#print axioms phaseDiff
#print axioms commitView

-- Both instances loaded the same original value before either save.
def readback (sparse : Bool) (original x y : α) :=
  if sparse && y == original then x else y

def receiverValue (first : Bool) (x y : α) := if first then x else y

theorem staleExact (first sparse : Bool) (original x y : α) :
    receiverValue first x y ≠ readback sparse original x y ↔
      x ≠ y ∧ first ≠ (sparse && y == original) := by
  unfold readback receiverValue
  cases first <;> cases h : (sparse && y == original) <;> simp [ne_comm]

-- A destination filter distinguishes any unequal endpoints, even if
-- unfiltered change flags agree. One endpoint may equal the original.
theorem filtersExact (original x y : α) :
    (∀ src dst, matchesPair src dst original x = matchesPair src dst original y) ↔
      x = y := by
  constructor
  · intro h
    apply Decidable.byContradiction
    intro ne
    have hx := h none (some x)
    have hy := h none (some y)
    simp [matchesPair, accepts, beq_eq_false_iff_ne.mpr ne, beq_eq_false_iff_ne.mpr (Ne.symm ne)] at hx hy
    exact ne (hx.symm.trans hy)
  · rintro rfl _ _
    rfl

theorem sparseDiff (original x y : α) :
    readback true original x y ≠ readback false original x y ↔
      y = original ∧ x ≠ y := by
  by_cases h : y = original <;> simp [readback, h]

#print axioms staleExact
#print axioms filtersExact
#print axioms sparseDiff

-- Delaying the second load makes its baseline x instead of original.
theorem freshReadback (sparse : Bool) (x y : α) : readback sparse x x y = y := by
  by_cases h : y = x <;> simp [readback, h]

theorem timingDiff (sparse : Bool) (original x y : α) :
    readback sparse original x y ≠ readback sparse x x y ↔
      sparse = true ∧ y = original ∧ x ≠ y := by
  rw [freshReadback]
  cases sparse <;> by_cases h : y = original <;> simp [readback, h]

theorem reversePair (src dst : Option α) (a b : α) :
    matchesPair src dst a b = matchesPair dst src b a := by
  simp [matchesPair, Bool.and_assoc, Bool.and_left_comm, Bool.and_comm, bne_comm]

theorem baselineExact (a x y : α) :
    (∀ src dst, matchesPair src dst a y = matchesPair src dst x y) ↔ a = x := by
  constructor
  · intro h
    apply (filtersExact y a x).mp
    intro src dst
    rw [reversePair src dst y a, reversePair src dst y x]
    exact h dst src
  · rintro rfl _ _
    rfl

#print axioms timingDiff
#print axioms baselineExact

def sameHistory (first : Bool) (a x y : α) : Prop :=
  ∀ src dst, matchesPair src dst a (receiverValue first x y) =
    matchesPair src dst (if first then a else x) (receiverValue first x y)

theorem jointExact (first sparse : Bool) (a x y : α) :
    (readback sparse a x y = readback sparse x x y ∧ sameHistory first a x y) ↔
      a = x ∨ (first = true ∧ (sparse = false ∨ y ≠ a)) := by
  have h := timingDiff sparse a x y
  have hs : sameHistory first a x y ↔ a = (if first then a else x) :=
    baselineExact _ _ _
  rw [hs]
  cases first <;> cases sparse <;> grind

#print axioms jointExact

structure Versioned (α : Type) where
  value : α
  version : Nat
  deriving DecidableEq

-- No SQL means no version check. A stale SQL update fails.
def attempt (sparse : Bool) (snapshot db : Versioned α) (v : α) : Option (Versioned α) :=
  if sparse && snapshot.value == v then some db
  else if snapshot.version = db.version then some ⟨v, db.version + 1⟩
  else none

def locked (late sparse : Bool) (start : Versioned α) (x y : α) : Bool × Versioned α :=
  let result := do
    let mid ← attempt sparse start start x
    attempt sparse (if late then mid else start) mid y
  (result.isNone, result.getD start)

theorem lateSuccess (sparse : Bool) (s : Versioned α) (x y : α) :
    (locked true sparse s x y).1 = false ∧ (locked true sparse s x y).2.value = y := by
  by_cases a : s.value = x <;> by_cases b : s.value = y <;> by_cases c : x = y <;>
    cases sparse <;> simp_all [locked, attempt]

theorem staleRollback (sparse : Bool) (s : Versioned α) (x y : α) :
    locked false sparse s x y = (true, s) ↔
      sparse = false ∨ (s.value ≠ x ∧ s.value ≠ y) := by
  by_cases a : s.value = x <;> by_cases b : s.value = y <;> by_cases c : x = y <;>
    cases sparse <;> simp_all [locked, attempt]

theorem lockedExact (sparse : Bool) (s : Versioned α) (x y : α) :
    locked false sparse s x y = locked true sparse s x y ↔
      sparse = true ∧ s.value = x := by
  by_cases a : s.value = x <;> by_cases b : s.value = y <;> by_cases c : x = y <;>
    cases sparse <;> simp_all [locked, attempt]

#print axioms lockedExact
#print axioms staleRollback

theorem silentDiff (sparse : Bool) (s : Versioned α) (x y : α) :
    ((locked false sparse s x y).1 = false ∧
      (locked false sparse s x y).2.value ≠ (locked true sparse s x y).2.value) ↔
      sparse = true ∧ s.value ≠ x ∧ s.value = y := by
  by_cases a : s.value = x <;> by_cases b : s.value = y <;> by_cases c : x = y <;>
    cases sparse <;> simp_all [locked, attempt]

#print axioms lateSuccess
#print axioms silentDiff

-- A conditional registration may suppress a true predicate. The final
-- save and the commit must share their eligibility and saved observation.
def hits (eligible matched : Bool) : Nat := if eligible && matched then 1 else 0

theorem gatedDiff (eligible₁ eligible₂ : Bool) (src dst : Option α)
    (s : State α) (next tail : α) :
    (let t := trace src dst s next tail
     hits eligible₁ t[1]!.1 + hits eligible₂ t[3]!.1 ≠ hits eligible₂ t[4]!.1) ↔
       eligible₁ = true ∧ (observe src dst s).2 = true := by
  change hits eligible₁ (observe src dst s).2 + hits eligible₂ (matchesPair src dst s.current next) ≠
    hits eligible₂ (matchesPair src dst s.current next) ↔ _
  cases eligible₁ <;> cases h : (observe src dst s).2 <;> simp [hits]

#print axioms gatedDiff

-- Compare the ordered saved transitions reported inside conditional bodies.
def emit (enabled : Bool) (a b : α) : List (α × α) :=
  if enabled && matchesPair none none a b then [(a, b)] else []

def payloads (first second commit : Bool) (a b c : α) :=
  (emit first a b ++ emit second b c, emit commit b c)

theorem payloadExact (first second commit : Bool) (a b c : α) :
    (payloads first second commit a b c).1 = (payloads first second commit a b c).2 ↔
      (first = false ∨ a = b) ∧ (second = commit ∨ b = c) := by
  by_cases ab : a = b <;> by_cases bc : b = c <;>
    cases first <;> cases second <;> cases commit <;>
    simp_all [payloads, emit, matchesPair, accepts]

theorem masked (first second commit : Bool) (a b c : α) :
    (let p := payloads first second commit a b c
     p.1.length = p.2.length ∧ p.1 ≠ p.2) ↔
    first = true ∧ a ≠ b ∧ second = false ∧ commit = true ∧ b ≠ c := by
  by_cases ab : a = b <;> by_cases bc : b = c <;>
    cases first <;> cases second <;> cases commit <;>
    simp_all [payloads, emit, matchesPair, accepts]

#print axioms payloadExact
#print axioms masked

-- Each pair gives the guard and the value at one earlier save.
def priorEvents (initial : α) : List (Bool × α) → List (α × α)
  | [] => []
  | (enabled, v) :: xs => emit enabled initial v ++ priorEvents v xs

def endpoint (initial : α) (xs : List (Bool × α)) := xs.foldl (fun _ e => e.2) initial

theorem listExact (prefixEvents : List (α × α)) (lastGate commitGate : Bool) (x y : α) :
    prefixEvents ++ emit lastGate x y = emit commitGate x y ↔
      (prefixEvents = [] ∧ (lastGate = commitGate ∨ x = y)) ∨
      (prefixEvents = [(x, y)] ∧ lastGate = false ∧ commitGate = true ∧ x ≠ y) := by
  by_cases h : x = y <;> cases lastGate <;> cases commitGate <;>
    simp_all [emit, matchesPair, accepts]

theorem historyExact (initial : α) (xs : List (Bool × α)) (lastGate commitGate : Bool) (y : α) :
    (let x := endpoint initial xs
     let earlier := priorEvents initial xs
     earlier ++ emit lastGate x y = emit commitGate x y ↔
       (earlier = [] ∧ (lastGate = commitGate ∨ x = y)) ∨
       (earlier = [(x, y)] ∧ lastGate = false ∧ commitGate = true ∧ x ≠ y)) :=
  listExact _ _ _ _ _

#print axioms historyExact

def tagged (i : Nat) (g : Bool) (a b : α) :=
  (emit g a b).map (fun p => (i, p))

def indexed (i : Nat) (a : α) : List (Bool × α) → List (Nat × α × α)
  | [] => []
  | (g,b) :: xs => tagged i g a b ++ indexed (i+1) b xs

theorem eraseIndex (i : Nat) (a : α) (xs : List (Bool × α)) :
    (indexed i a xs).map Prod.snd = priorEvents a xs := by
  induction xs generalizing i a with
  | nil => rfl
  | cons e xs ih =>
    rcases e with ⟨g,b⟩
    simp [indexed, priorEvents, tagged, ih, Function.comp_def]

theorem beforeLast (i : Nat) (a : α) (xs : List (Bool × α)) :
    ∀ p ∈ indexed i a xs, p.1 < i + xs.length := by
  induction xs generalizing i a with
  | nil => simp [indexed]
  | cons e xs ih =>
    rcases e with ⟨g,b⟩
    intro p hp
    simp only [indexed, List.mem_append, tagged, List.mem_map, List.length_cons] at *
    rcases hp with ⟨q, _, rfl⟩ | h
    · simp
    · have := ih (i+1) b p h
      omega

theorem originExact (a : α) (xs : List (Bool × α)) (g k : Bool) (y : α) :
    indexed 0 a xs ++ tagged xs.length g (endpoint a xs) y =
      tagged xs.length k (endpoint a xs) y ↔
      priorEvents a xs = [] ∧ (g = k ∨ endpoint a xs = y) := by
  have empty : indexed 0 a xs = [] ↔ priorEvents a xs = [] := by
    rw [← eraseIndex 0 a xs, List.map_eq_nil_iff]
  rw [← empty]
  have bound := beforeLast 0 a xs
  generalize indexed 0 a xs = ps at *
  cases ps with
  | nil =>
    by_cases h : endpoint a xs = y <;> cases g <;> cases k <;>
      simp_all [tagged, emit, matchesPair, accepts]
  | cons p ps =>
    have lt := bound p (by simp)
    have ne : p.1 ≠ xs.length := by omega
    simp only [List.cons_append, List.cons_ne_nil, false_and, iff_false]
    intro eq
    have hp : p ∈ tagged xs.length k (endpoint a xs) y := eq ▸ List.mem_cons_self
    obtain ⟨q, _, hq⟩ := List.mem_map.mp hp
    exact ne (congrArg Prod.fst hq.symm)

#print axioms originExact

-- Entry is recorded before testing the saved change in the body.
def enter (i : Nat) (enabled : Bool) : List Nat := if enabled then [i] else []

def entries (i : Nat) : List Bool → List Nat
  | [] => []
  | g :: gs => enter i g ++ entries (i+1) gs

theorem entryExact (i : Nat) (gs : List Bool) (g k : Bool) :
    entries i gs ++ enter (i + gs.length) g = enter (i + gs.length) k ↔
      true ∉ gs ∧ g = k := by
  induction gs generalizing i with
  | nil => cases g <;> cases k <;> simp [entries, enter]
  | cons head rest ih =>
    cases head
    · have shift : i + (false :: rest).length = i + 1 + rest.length := by simp; omega
      simpa only [entries, shift, show enter i false = [] from rfl, List.nil_append,
        List.mem_cons, Bool.true_eq_false, false_or] using ih (i+1)
    · cases k <;> simp [entries, enter]

theorem disabled (i : Nat) (a : α) (xs : List (Bool × α))
    (h : true ∉ xs.map Prod.fst) : indexed i a xs = [] := by
  induction xs generalizing i a with
  | nil => rfl
  | cons e rest ih =>
    rcases e with ⟨g,b⟩
    cases g <;> simp_all [indexed, tagged, emit]

theorem entryRefines (a : α) (xs : List (Bool × α)) (g k : Bool) (y : α)
    (h : entries 0 (xs.map Prod.fst) ++ enter xs.length g = enter xs.length k) :
    indexed 0 a xs ++ tagged xs.length g (endpoint a xs) y =
      tagged xs.length k (endpoint a xs) y := by
  have test := entryExact 0 (xs.map Prod.fst) g k
  simp only [List.length_map, Nat.zero_add] at test
  obtain ⟨off, eq⟩ := test.mp h
  simp [disabled 0 a xs off, eq]

#print axioms entryRefines
end Sigfactory.SaveBoundary
