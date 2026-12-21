import ReceiptClaim

namespace Sigfactory.ReceiptClaim.Flow
open SavePredicate

-- A loop-free method with immutable boolean inputs and successful writes.
inductive Stmt where
  | skip
  | stop
  | emit (isData : Bool)
  | branch (index : Nat) (yes no : Stmt)
  | seq (first rest : Stmt)

abbrev Env := Nat → Bool

-- Operational observation: did control return early, and in what order
-- did writes execute? Repetition is significant.
def trace (e : Env) : Stmt → Bool × List Bool
  | .skip => (false, [])
  | .stop => (true, [])
  | .emit b => (false, [b])
  | .branch i y n => if e i then trace e y else trace e n
  | .seq x y =>
    let a := trace e x
    if a.1 then a else ((trace e y).1, a.2 ++ (trace e y).2)

def falls (e : Env) : Stmt → Bool
  | .skip | .emit _ => true
  | .stop => false
  | .branch i y n => if e i then falls e y else falls e n
  | .seq x y => falls e x && falls e y

def visits (e : Env) (b : Bool) : Stmt → Nat
  | .skip | .stop => 0
  | .emit c => if c == b then 1 else 0
  | .branch i y n => if e i then visits e b y else visits e b n
  | .seq x y => visits e b x + if falls e x then visits e b y else 0

theorem exactFalls (e : Env) (s : Stmt) : falls e s = !(trace e s).1 := by
  induction s with
  | branch i y n hy hn => cases h : e i <;> simp [trace, falls, h, hy, hn]
  | seq x y hx hy => cases h : (trace e x).1 <;> simp [trace, falls, hx, hy, h]
  | _ => rfl

theorem exactVisits (e : Env) (b : Bool) (s : Stmt) :
    visits e b s = (trace e s).2.count b := by
  induction s with
  | branch i y n hy hn => cases h : e i <;> simp [trace, visits, h, hy, hn]
  | seq x y hx hy => cases h : (trace e x).1 <;>
      simp [trace, visits, exactFalls, hx, hy, h, List.count_append]
  | emit c => cases b <;> cases c <;> rfl
  | _ => rfl

-- Refuse repeated writes before reducing counts to presence bits.
def eligible (e : Env) (s : Stmt) :=
  visits e true s ≤ 1 ∧ visits e false s ≤ 1

theorem recovery {α : Type} (f g : α → α) (a : α) (e : Env) (s : Stmt)
    (ok : eligible e s) (data receipt : List Nat) :
    (∀ rb, let w := ((trace e s).2.contains true && retained rb data)
           let r := recover f g a w ((trace e s).2.contains false && retained rb receipt)
           r.value = onceResult f g a w ∧ r.applications = 1) ↔
      visits e true s = visits e false s ∧
      (visits e true s = 1 → ∀ i, i ∈ data ↔ i ∈ receipt) := by
  simp only [guardedRecovery]
  have hit (b : Bool) : (trace e s).2.contains b = decide (visits e b s > 0) := by
    simp [exactVisits, List.count_pos_iff]
  rw [hit, hit]
  unfold eligible at ok
  rw [Bool.eq_iff_iff (a := decide (visits e true s > 0)) (b := decide (visits e false s > 0))]
  simp only [decide_eq_true_eq]
  constructor
  · rintro ⟨h, k⟩
    exact ⟨by omega, fun one => k (by omega)⟩
  · rintro ⟨h, k⟩
    exact ⟨by omega, fun pos => k (by omega)⟩

#print axioms recovery
end Sigfactory.ReceiptClaim.Flow

namespace Sigfactory.ReceiptClaim.Flow
def earlier : Stmt :=
  .seq (.branch 0 .stop .skip) (.seq (.branch 1 .stop .skip) (.seq (.emit true) (.emit false)))
def later : Stmt :=
  .seq (.branch 0 .stop .skip) (.seq (.emit true) (.seq (.branch 1 .stop .skip) (.emit false)))

theorem changedExactly (e : Env) :
    trace e earlier ≠ trace e later ↔ e 0 = false ∧ e 1 = true := by
  cases a : e 0 <;> cases b : e 1 <;> simp [earlier, later, trace, a, b]

#print axioms changedExactly
end Sigfactory.ReceiptClaim.Flow

namespace Sigfactory.ReceiptClaim.Validation
open SavePredicate

-- Two distinct records, one top-level transaction. Ignore false returns.
-- Catch RecordInvalid around the whole pair, inside or outside the boundary.
def saved (bang inside firstOK secondOK : Bool) : Bool × Bool :=
  let raised := bang && !(firstOK && secondOK)
  let commit := !raised || inside
  (commit && firstOK, commit && (!bang || firstOK) && secondOK)

def observed (bang inside dataFirst firstOK secondOK : Bool) :=
  let p := saved bang inside firstOK secondOK
  if dataFirst then p else p.swap

theorem movedHandler (bang dataFirst firstOK secondOK : Bool) :
    observed bang true dataFirst firstOK secondOK ≠
      observed bang false dataFirst firstOK secondOK ↔
    bang = true ∧ firstOK = true ∧ secondOK = false := by
  cases bang <;> cases dataFirst <;> cases firstOK <;> cases secondOK <;> decide

theorem safeRetry {α : Type} (f g : α → α) (a : α)
    (bang inside dataFirst firstOK secondOK : Bool) :
    (let p := observed bang inside dataFirst firstOK secondOK
     let r := recover f g a p.1 p.2
     r.value = onceResult f g a p.1 ∧ r.applications = 1) ↔
    (if bang then ¬ (inside = true ∧ firstOK = true ∧ secondOK = false)
     else firstOK = secondOK) := by
  simp only [receiptExact]
  cases bang <;> cases inside <;> cases dataFirst <;> cases firstOK <;> cases secondOK <;> decide

#print axioms movedHandler
#print axioms safeRetry

-- Both versions catch validation exceptions, but the bang version
-- short-circuits on the first invalid row.
theorem bangChange (inside dataFirst firstOK secondOK : Bool) :
    observed false inside dataFirst firstOK secondOK ≠
      observed true inside dataFirst firstOK secondOK ↔
    (firstOK = false ∧ secondOK = true) ∨
    (inside = false ∧ firstOK = true ∧ secondOK = false) := by
  cases inside <;> cases dataFirst <;> cases firstOK <;> cases secondOK <;> decide

#print axioms bangChange

-- Rescue just outside a joined block still runs inside the outer transaction.
def visible (separate bang inside dataFirst firstOK secondOK : Bool) :=
  observed bang (inside || !separate) dataFirst firstOK secondOK

def durable (commit separate bang inside dataFirst firstOK secondOK : Bool) :=
  if commit then visible separate bang inside dataFirst firstOK secondOK else (false, false)

theorem visibleChange (bang inside dataFirst firstOK secondOK : Bool) :
    visible false bang inside dataFirst firstOK secondOK ≠
      visible true bang inside dataFirst firstOK secondOK ↔
    inside = false ∧ bang = true ∧ firstOK = true ∧ secondOK = false := by
  cases inside <;> simp [visible, movedHandler]

theorem durableChange (commit bang inside dataFirst firstOK secondOK : Bool) :
    durable commit false bang inside dataFirst firstOK secondOK ≠
      durable commit true bang inside dataFirst firstOK secondOK ↔
    commit = true ∧ inside = false ∧ bang = true ∧ firstOK = true ∧ secondOK = false := by
  cases commit <;> simp [durable, visibleChange]

theorem nestedRetry {α : Type} (f g : α → α) (a : α)
    (commit separate bang inside dataFirst firstOK secondOK : Bool) :
    (let p := durable commit separate bang inside dataFirst firstOK secondOK
     let r := recover f g a p.1 p.2
     r.value = onceResult f g a p.1 ∧ r.applications = 1) ↔
    (commit = false ∨
      (if bang then ¬ ((inside || !separate) = true ∧ firstOK = true ∧ secondOK = false)
       else firstOK = secondOK)) := by
  cases commit
  · simp [durable, receiptExact]
  · simp only [durable, visible, ite_true, Bool.true_eq_false, false_or]
    exact safeRetry f g a bang (inside || !separate) dataFirst firstOK secondOK

#print axioms visibleChange
#print axioms durableChange
#print axioms nestedRetry

-- A caller can return an observation taken before the outer rollback.
theorem callerChange {α : Type} (read : Bool × Bool → α)
    (bang inside dataFirst firstOK secondOK : Bool) :
    read (visible false bang inside dataFirst firstOK secondOK) ≠
      read (visible true bang inside dataFirst firstOK secondOK) ↔
    inside = false ∧ bang = true ∧ firstOK = true ∧ secondOK = false ∧
      read (dataFirst, !dataFirst) ≠ read (false, false) := by
  constructor
  · intro diff
    obtain ⟨rfl, rfl, rfl, rfl⟩ :=
      (visibleChange bang inside dataFirst firstOK secondOK).mp
        (fun h => diff (congrArg read h))
    refine ⟨rfl, rfl, rfl, rfl, ?_⟩
    cases dataFirst <;> exact diff
  · rintro ⟨rfl, rfl, rfl, rfl, diff⟩
    cases dataFirst <;> exact diff

#print axioms callerChange
end Sigfactory.ReceiptClaim.Validation

namespace Sigfactory.ReceiptClaim.Boundary
open Validation

structure Block where
  id : Nat
  fresh : Bool
  joinable : Bool

def opens (parent : Bool) (b : Block) := b.fresh || !parent

-- A joined block cannot change the effective parent's joinability.
def nextParent (parent : Bool) (b : Block) :=
  if opens parent b then b.joinable else parent

def path (parent : Bool) : List Block → List Nat
  | [] => []
  | b :: bs =>
    let rest := path (nextParent parent b) bs
    if opens parent b then b.id :: rest else rest

-- Execute the single leaf write, then unwind each enclosing block.
def unwind (rb : Nat → Bool) (parent : Bool) : List Block → Bool
  | [] => true
  | b :: bs =>
    let inner := unwind rb (nextParent parent b) bs
    if !b.fresh && parent then inner else inner && !rb b.id

theorem inferred (rb : Nat → Bool) (parent : Bool) (bs : List Block) :
    unwind rb parent bs = retained rb (path parent bs) := by
  induction bs generalizing parent with
  | nil => rfl
  | cons b bs ih =>
    rw [unwind, ih, path]
    cases parent <;> cases h : b.fresh <;>
      simp [opens, h, retained, Bool.and_comm]

theorem toggle (parent bang inside dataFirst firstOK secondOK : Bool) :
    visible (opens parent ⟨0, false, true⟩) bang inside dataFirst firstOK secondOK ≠
      visible (opens parent ⟨0, true, true⟩) bang inside dataFirst firstOK secondOK ↔
    parent = true ∧ inside = false ∧ bang = true ∧ firstOK = true ∧ secondOK = false := by
  cases parent <;> simp [opens, visibleChange]

#print axioms inferred
#print axioms toggle

-- Start with no open transaction. Shared block occurrences must use
-- identical IDs on both paths, and distinct occurrences need fresh IDs.
theorem sameFate (data receipt : List Block) :
    (∀ rb, unwind rb false data = unwind rb false receipt) ↔
      ∀ i, i ∈ path false data ↔ i ∈ path false receipt := by
  simp only [inferred, domains]

#print axioms sameFate
end Sigfactory.ReceiptClaim.Boundary

namespace Sigfactory.ReceiptClaim.Boundary

-- A successful create! opens an implicit transaction if it cannot join.
-- Track a single record's event during unwinding.
inductive Event where
  | pending | fired | cancelled
  deriving DecidableEq, BEq

def event (rb : Nat → Bool) (parent : Bool) : List Block → Event
  | [] => if parent then .pending else .fired
  | b :: bs =>
    match event rb (nextParent parent b) bs with
    | .pending =>
      if opens parent b && rb b.id then .cancelled
      else if parent then .pending else .fired
    | other => other

-- A successful suffix below a non-joinable frame has already dispatched.
def early (rb : Nat → Bool) (parent : Bool) : List Block → Bool
  | [] => false
  | b :: bs =>
    let child := nextParent parent b
    (!child && unwind rb child bs) || early rb child bs

theorem eventExact (rb : Nat → Bool) (parent : Bool) (bs : List Block) :
    event rb parent bs =
      if early rb parent bs then .fired
      else if unwind rb parent bs then (if parent then .pending else .fired)
      else .cancelled := by
  induction bs generalizing parent with
  | nil => simp [event, early, unwind]
  | cons b bs ih =>
    rw [event, ih, early, unwind]
    cases e : early rb (nextParent parent b) bs <;>
      cases u : unwind rb (nextParent parent b) bs <;>
      cases c : nextParent parent b <;>
      cases parent <;> cases h : b.fresh <;> cases r : rb b.id <;> simp [opens, h]

theorem firedThenLost (rb : Nat → Bool) (bs : List Block) :
    (event rb false bs = .fired ∧ retained rb (path false bs) = false) ↔
      early rb false bs = true ∧ unwind rb false bs = false := by
  rw [eventExact, ← inferred]
  cases early rb false bs <;> cases unwind rb false bs <;> decide

#print axioms firedThenLost

theorem callbackOnly (rb : Nat → Bool) (a b : List Block)
    (same : unwind rb false a = unwind rb false b) :
    event rb false a ≠ event rb false b ↔
      unwind rb false b = false ∧ early rb false a ≠ early rb false b := by
  rw [eventExact, eventExact, same]
  cases unwind rb false b <;> cases early rb false a <;> cases early rb false b <;> decide

theorem lastOption (parent : Bool) (bs : List Block) (i : Nat) (fresh : Bool) :
    path parent (bs ++ [⟨i, fresh, false⟩]) = path parent (bs ++ [⟨i, fresh, true⟩]) := by
  induction bs generalizing parent with
  | nil => simp [path, opens]
  | cons b bs ih => simp only [List.cons_append, path, ih]

#print axioms callbackOnly
#print axioms lastOption

-- First sample immediately after create!, then after each transaction call.
def samples (rb : Nat → Bool) (parent : Bool) : List Block → List Bool
  | [] => [!parent]
  | b :: bs => samples rb (nextParent parent b) bs ++ [event rb parent (b :: bs) == .fired]

def effective (parent : Bool) (bs : List Block) :=
  bs.foldl nextParent parent

theorem immediate (rb : Nat → Bool) (parent : Bool) (bs : List Block) :
    (samples rb parent bs).head? = some (!effective parent bs) := by
  induction bs generalizing parent with
  | nil => rfl
  | cons b bs ih =>
    rw [samples, List.head?_append, ih]
    rfl

def leaf (bs : List Block) (i : Nat) (fresh joinable : Bool) :=
  bs ++ [⟨i, fresh, joinable⟩]

theorem immediateDiff (rb : Nat → Bool) (bs : List Block) (i : Nat) (fresh : Bool) :
    (samples rb false (leaf bs i fresh false)).head? ≠
      (samples rb false (leaf bs i fresh true)).head? ↔
    fresh = true ∨ effective false bs = false := by
  rw [immediate, immediate]
  unfold leaf effective
  simp only [List.foldl_append, List.foldl_cons, List.foldl_nil]
  cases bs.foldl nextParent false <;> cases fresh <;> simp [nextParent, opens]

#print axioms immediateDiff

theorem joinedLeaf (rb : Nat → Bool) (parent : Bool) (bs : List Block) (i : Nat)
    (joins : effective parent bs = true) :
    event rb parent (leaf bs i false false) = event rb parent (leaf bs i false true) ∧
    samples rb parent (leaf bs i false false) = samples rb parent (leaf bs i false true) := by
  induction bs generalizing parent with
  | nil =>
    change parent = true at joins
    subst parent
    exact ⟨rfl, rfl⟩
  | cons b bs ih =>
    obtain ⟨he, hs⟩ := ih (nextParent parent b) joins
    change event rb parent (b :: leaf bs i false false) = event rb parent (b :: leaf bs i false true) ∧
      samples rb parent (b :: leaf bs i false false) = samples rb parent (b :: leaf bs i false true)
    constructor
    · rw [event, event, he]
    · rw [samples, samples, hs, event, event, he]

theorem sampledDiff (rb : Nat → Bool) (bs : List Block) (i : Nat) (fresh : Bool) :
    samples rb false (leaf bs i fresh false) ≠ samples rb false (leaf bs i fresh true) ↔
    fresh = true ∨ effective false bs = false := by
  constructor
  · intro h
    cases fresh with
    | true => exact Or.inl rfl
    | false =>
      cases hp : effective false bs with
      | false => exact Or.inr rfl
      | true => exact (h (joinedLeaf rb false bs i hp).2).elim
  · exact fun h eq => (immediateDiff rb bs i fresh).mpr h (congrArg List.head? eq)

#print axioms sampledDiff

-- Optional reads preserve missing checkpoints. A caller cannot silently
-- substitute false for an absent observation.
def reads (xs : List Bool) (sites : List Nat) := sites.map (fun i => xs[i]?)

theorem review (xs ys : List Bool) (sites : List Nat) :
    reads xs sites ≠ reads ys sites ↔ ∃ i ∈ sites, xs[i]? ≠ ys[i]? := by
  induction sites with
  | nil => simp [reads]
  | cons i is ih =>
    change xs[i]? :: reads xs is ≠ ys[i]? :: reads ys is ↔ _
    by_cases h : xs[i]? = ys[i]?
    · simp [h, ih]
    · simp [h]

#print axioms review

-- Independent ordered inventories, under a common checkpoint numbering.
-- Only a known empty inventory means there are no reads.
def classify (xs ys : List Bool) (before after : Option (List Nat)) : Option Bool :=
  match before, after with
  | some a, some b =>
    if a = b ∧ xs.length = ys.length ∧ ∀ i ∈ a, i < xs.length then
      some (decide (reads xs a ≠ reads ys a))
    else none
  | _, _ => none

theorem classified (xs ys : List Bool) (before after : Option (List Nat)) (changed : Bool) :
    classify xs ys before after = some changed ↔
      ∃ sites, before = some sites ∧ after = some sites ∧ xs.length = ys.length ∧
        (∀ i ∈ sites, i < xs.length) ∧
        (changed = true ↔ ∃ i ∈ sites, xs[i]? ≠ ys[i]?) := by
  cases before with
  | none => simp [classify]
  | some a =>
    cases after with
    | none => simp [classify]
    | some b =>
      by_cases same : a = b
      · subst b
        cases changed <;> simp [classify, review, and_assoc]
      · simp [classify, same, Ne.symm same]

#guard classify [true] [false] none none == none
#guard classify [true] [false] (some []) (some []) == some false
#guard classify [true] [false] (some [1]) (some [1]) == none
#guard classify [true] [false] (some [0]) (some []) == none
#guard classify [true] [false] (some [0]) (some [0]) == some true

#print axioms classified

-- A stable operation name and its observation phase. Repeated operation
-- names need distinct occurrence identifiers supplied by extraction.
inductive Phase where
  | created | exited
  deriving DecidableEq, Repr

abbrev Label := String × Phase

def labeled (xs ys : List Bool) (left right : List Label)
    (before after : Option (List Nat)) : Option Bool :=
  if left = right ∧ left.Nodup ∧ left.length = xs.length ∧ right.length = ys.length then
    classify xs ys before after
  else none

theorem labeledExact (xs ys : List Bool) (left right : List Label)
    (before after : Option (List Nat)) (changed : Bool) :
    labeled xs ys left right before after = some changed ↔
    left = right ∧ left.Nodup ∧ left.length = xs.length ∧ right.length = ys.length ∧
    ∃ sites, before = some sites ∧ after = some sites ∧ xs.length = ys.length ∧
      (∀ i ∈ sites, i < xs.length) ∧
      (changed = true ↔ ∃ i ∈ sites, xs[i]? ≠ ys[i]?) := by
  unfold labeled
  split
  · rename_i h
    rw [classified]
    exact ⟨fun p => ⟨h.1, h.2.1, h.2.2.1, h.2.2.2, p⟩, fun p => p.2.2.2.2⟩
  · rename_i h
    exact ⟨fun p => by contradiction, fun p => (h ⟨p.1, p.2.1, p.2.2.1, p.2.2.2.1⟩).elim⟩

#guard labeled [true] [true] [("save", .created)] [("save", .exited)] (some [0]) (some [0]) == none
#guard labeled [true] [true] [("save", .created)] [("other", .created)] (some [0]) (some [0]) == none
#guard labeled [true] [true] [] [] (some []) (some []) == none

#print axioms labeledExact

def labels (operation : String) (name : Nat → String) (bs : List Block) : List Label :=
  (operation, .created) :: bs.reverse.map (fun b => (name b.id, .exited))

theorem labelsLength (operation : String) (name : Nat → String)
    (rb : Nat → Bool) (parent : Bool) (bs : List Block) :
    (labels operation name bs).length = (samples rb parent bs).length := by
  simp only [labels, List.length_cons, List.length_map, List.length_reverse]
  induction bs generalizing parent with
  | nil => rfl
  | cons b bs ih => simp [samples, ← ih]

#print axioms labelsLength

-- Single-child syntax tree. Keep structural names independent of options.
structure Chain where
  createName : String
  scopes : List (String × Block)

def schema (c : Chain) : List Label :=
  (c.createName, .created) :: c.scopes.reverse.map (fun p => (p.1, .exited))

theorem schemaExact (a b : Chain) :
    schema a = schema b ↔
      a.createName = b.createName ∧ a.scopes.map Prod.fst = b.scopes.map Prod.fst := by
  have shape (c : Chain) :
      schema c = (c.createName, .created) ::
        (c.scopes.map Prod.fst).reverse.map (fun s => (s, Phase.exited)) := by
    simp [schema, List.map_reverse, Function.comp_def]
  rw [shape, shape, List.cons.injEq]
  constructor
  · rintro ⟨headEq, tailEq⟩
    refine ⟨congrArg Prod.fst headEq, ?_⟩
    have h := congrArg (fun xs : List Label => (xs.map Prod.fst).reverse) tailEq
    simpa [Function.comp_def] using h
  · rintro ⟨ha, hb⟩
    rw [ha, hb]
    exact ⟨rfl, rfl⟩

def sourceCheck (a b : Chain) (before after : Option (List Nat)) :=
  labeled (samples (fun _ => false) false (a.scopes.map Prod.snd))
    (samples (fun _ => false) false (b.scopes.map Prod.snd))
    (schema a) (schema b) before after

theorem grounded (a b : Chain) (before after : Option (List Nat)) (v : Bool)
    (h : sourceCheck a b before after = some v) :
    a.createName = b.createName ∧ a.scopes.map Prod.fst = b.scopes.map Prod.fst :=
  (schemaExact a b).mp ((labeledExact _ _ _ _ _ _ _).mp h).1

#print axioms grounded
end Sigfactory.ReceiptClaim.Boundary
