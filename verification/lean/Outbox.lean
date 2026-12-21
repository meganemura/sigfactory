namespace Sigfactory.Outbox

-- One key, sequential attempts. A completed mark requires acceptance.
inductive Step where
  | before | afterAccept | marked
  deriving DecidableEq

structure State where
  stored : Bool
  pending : Bool
  accepted : Nat
  deriving DecidableEq

def dispatch (s : State) (event : Step) : State :=
  if s.pending then
    match event with
    | .before => s
    | .afterAccept => { s with accepted := s.accepted + 1 }
    | .marked => { s with pending := false, accepted := s.accepted + 1 }
  else s

def run (commit : Bool) (events : List Step) :=
  events.foldl dispatch ⟨commit, commit, 0⟩

theorem rollback (events) : run false events = ⟨false,false,0⟩ := by
  unfold run
  induction events with
  | nil => rfl
  | cons e es ih => exact ih

theorem stop (s : State) (done : s.pending = false) (events : List Step) :
    events.foldl dispatch s = s := by
  induction events with
  | nil => rfl
  | cons e es ih => simp [dispatch, done, ih]

-- Count deliveries before the first mark separately from the mark itself.
theorem account (events : List Step) (n : Nat) :
    events.foldl dispatch ⟨true,true,n⟩ =
      ⟨true, !(events.contains .marked),
        n + (events.takeWhile (· != .marked)).count .afterAccept +
          (if events.contains .marked then 1 else 0)⟩ := by
  induction events generalizing n with
  | nil => simp
  | cons e es ih =>
    cases e <;> simp [dispatch, stop, ih,
      Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

theorem recoverable (events) :
    (run true events).pending = true ∨ 0 < (run true events).accepted := by
  unfold run
  rw [account]
  cases h : List.contains events Step.marked <;> simp

#guard decide (run true [.afterAccept, .marked] = ⟨true,false,2⟩)
#print axioms rollback
#print axioms account
#print axioms recoverable

-- After a crash the dispatcher sees only its local durable fields.
-- The same future script cannot yield one acceptance in both worlds.
def localView (s : State) := (s.stored, s.pending)

theorem ambiguous (plan : Bool × Bool → List Step) :
    ∃ a b : State, a = run true [.before] ∧ b = run true [.afterAccept] ∧
      localView a = localView b ∧
      ¬ (((plan (localView a)).foldl dispatch a).accepted = 1 ∧
         ((plan (localView b)).foldl dispatch b).accepted = 1) := by
  refine ⟨_, _, rfl, rfl, rfl, ?_⟩
  let events := plan (true, true)
  change ¬ ((events.foldl dispatch ⟨true,true,0⟩).accepted = 1 ∧
    (events.foldl dispatch ⟨true,true,1⟩).accepted = 1)
  rw [account, account]
  dsimp
  omega

#print axioms ambiguous

-- Independent commit bits also model failures between split writes.
structure Delivery where
  key : Nat
  receipt : Bool
  effect : Bool

structure Receiver where
  seen : Bool
  updates : Nat
  deriving DecidableEq

def consume (key : Nat) (s : Receiver) (d : Delivery) : Receiver :=
  if s.seen || d.key != key then s
  else ⟨d.receipt, s.updates + if d.effect then 1 else 0⟩

def receive (key : Nat) (ds : List Delivery) :=
  ds.foldl (consume key) ⟨false,0⟩

theorem onceSeen (key n) (ds : List Delivery) :
    ds.foldl (consume key) ⟨true,n⟩ = ⟨true,n⟩ := by
  induction ds <;> simp_all [consume]

theorem atomic (key ds) (paired : ∀ d ∈ ds, d.receipt = d.effect) :
    receive key ds =
      if ds.any (fun d => d.key == key && d.receipt) then ⟨true,1⟩ else ⟨false,0⟩ := by
  unfold receive
  induction ds with
  | nil => rfl
  | cons d ds ih =>
    have eq := paired d (by simp)
    specialize ih (fun _ h => paired _ (by simp [h]))
    by_cases hk : d.key = key <;> cases he : d.effect <;>
      simp [consume, hk, eq, he, onceSeen, ih]

theorem bounded (key ds) (paired : ∀ d ∈ ds, d.receipt = d.effect) :
    (receive key ds).updates ≤ 1 := by
  rw [atomic _ _ paired]
  split <;> decide

-- A later successful retry cannot repair split commits.
#guard decide (receive 1 [⟨1,true,false⟩, ⟨1,true,true⟩] = ⟨true,0⟩)
#guard decide (receive 1 [⟨1,false,true⟩, ⟨1,true,true⟩] = ⟨true,2⟩)
#print axioms atomic
#print axioms bounded

-- Completion of dispatch alone says nothing about worker progress.
theorem completed (key events) (ds : List Delivery)
    (marked : (run true events).pending = false)
    (progress : 0 < (run true events).accepted →
      ∃ d ∈ ds, d.key = key ∧ d.receipt = true)
    (paired : ∀ d ∈ ds, d.receipt = d.effect) :
    (receive key ds).updates = 1 := by
  have sent := (recoverable events).resolve_left (by simp [marked])
  obtain ⟨d, mem, hk, hr⟩ := progress sent
  rw [atomic _ _ paired, ite_eq_left (List.any_eq_true.mpr ⟨d, mem, by simp [hk, hr]⟩)]
#print axioms completed

-- Project to a single event. Losing a claim has no durable effect.
inductive Action where
  | claim (worker : Nat)
  | finish (worker : Nat) (commit : Bool)

structure Race where
  owner : Option Nat
  durable : Receiver
  deriving DecidableEq

def advance (r : Race) : Action → Race
  | .claim w =>
    if r.owner.isNone && !r.durable.seen then { r with owner := some w } else r
  | .finish w commit =>
    if r.owner == some w then
      if commit then ⟨none, ⟨true, r.durable.updates + 1⟩⟩
      else { r with owner := none }
    else r

def serial (r : Race) : Action → List Delivery
  | .claim _ => []
  | .finish w commit =>
    if r.owner == some w then [⟨0,commit,commit⟩] else []

def FreeAfterCommit (r : Race) := r.durable.seen = true → r.owner = none

theorem stepSerial (r : Race) (a : Action) (h : FreeAfterCommit r) :
    FreeAfterCommit (advance r a) ∧
    (advance r a).durable = (serial r a).foldl (consume 0) r.durable := by
  obtain ⟨owner, seen, n⟩ := r
  cases a <;> cases seen <;> cases owner <;>
    simp [FreeAfterCommit, advance, serial] at h ⊢ <;>
    grind [consume]

def initialRace : Race := ⟨none, ⟨false,0⟩⟩

theorem serialize (actions : List Action) (r : Race) (ds : List Delivery)
    (free : FreeAfterCommit r) (eq : r.durable = receive 0 ds)
    (paired : ∀ d ∈ ds, d.receipt = d.effect) :
    ∃ out, (actions.foldl advance r).durable = receive 0 out ∧
      ∀ d ∈ out, d.receipt = d.effect := by
  induction actions generalizing r ds with
  | nil => exact ⟨ds, eq, paired⟩
  | cons a tail ih =>
    obtain ⟨inv, step⟩ := stepSerial r a free
    apply ih (advance r a) (ds ++ serial r a) inv
    · rw [step, eq, receive, receive, List.foldl_append]
    · intro d hd
      rcases List.mem_append.mp hd with old | added
      · exact paired d old
      · cases a <;> simp [serial] at added
        rw [added.2]

theorem raceBound (actions : List Action) :
    (actions.foldl advance initialRace).durable.updates ≤ 1 := by
  obtain ⟨ds, eq, paired⟩ := serialize actions initialRace [] (by simp [FreeAfterCommit, initialRace]) rfl (by simp)
  rw [eq]
  exact bounded 0 ds paired

#print axioms raceBound

-- A conflicting insert waits. At repeatable read a serialization
-- failure after the first commit requires a fresh transaction.
inductive Reply where
  | inserted | skipped | restart
  deriving DecidableEq

def reply (repeatable firstCommit : Bool) : Reply :=
  if firstCommit then (if repeatable then .restart else .skipped) else .inserted

def afterRetry (repeatable firstCommit : Bool) :=
  match reply repeatable firstCommit with
  | .restart => Reply.skipped
  | other => other

def contested (repeatable firstCommit secondCommit : Bool) :=
  let sequence : List Action := [.claim 1, .claim 2, .finish 1 firstCommit]
  let next : List Action := if afterRetry repeatable firstCommit = .inserted then
    [.claim 2, .finish 2 secondCommit] else []
  (sequence ++ next).foldl advance initialRace

theorem contestedExact (repeatable firstCommit secondCommit) :
    contested repeatable firstCommit secondCommit =
      if firstCommit || secondCommit then ⟨none, ⟨true,1⟩⟩ else initialRace := by
  cases repeatable <;> cases firstCommit <;> cases secondCommit <;> decide

#print axioms contestedExact

-- One row, successful statement, conflict skips the insert.
inductive Guard where
  | truthy | returned | affected

def fires (g : Guard) (returning won : Bool) :=
  match g with
  | .truthy => true
  | .returned => returning && won
  | .affected => won

theorem guardExact (g returning) :
    (∀ won, fires g returning won = won) ↔
      g = .affected ∨ (g = .returned ∧ returning = true) := by
  cases g <;> cases returning <;> simp [fires, Bool.forall_bool]

-- Evaluate the Ruby guard even on a duplicate.
def guarded (g : Guard) (returning : Bool) (s : Receiver) (commit : Bool) : Receiver :=
  if commit then ⟨true, s.updates + if fires g returning (!s.seen) then 1 else 0⟩ else s

theorem guardedStep (g returning)
    (valid : g = Guard.affected ∨ (g = .returned ∧ returning = true))
    (s : Receiver) (commit : Bool) :
    guarded g returning s commit = consume 0 s ⟨0, commit, commit⟩ := by
  obtain ⟨seen,n⟩ := s
  cases seen <;> cases commit <;> simp [guarded, consume, (guardExact _ _).mpr valid]

theorem gatedBound (g returning)
    (valid : g = Guard.affected ∨ (g = .returned ∧ returning = true))
    (commits : List Bool) :
    (commits.foldl (guarded g returning) ⟨false,0⟩).updates ≤ 1 := by
  have eq : guarded g returning = fun s b => consume 0 s ⟨0,b,b⟩ :=
    funext fun s => funext fun b => guardedStep _ _ valid s b
  rw [eq, ← List.foldl_map (f := fun b => (⟨0,b,b⟩ : Delivery)) (g := consume 0)]
  apply bounded
  intro d hd
  obtain ⟨b, _, rfl⟩ := List.mem_map.mp hd
  rfl

#print axioms guardExact
#print axioms gatedBound

-- Single unique index, no other writers, successful conflict-skipping insert.
def batch (seen : List Nat) : List Nat → List Nat
  | [] => []
  | k :: rest =>
    if k ∈ seen then batch seen rest else k :: batch (k :: seen) rest

theorem wonExactly (seen keys : List Nat) (k : Nat) :
    k ∈ batch seen keys ↔ k ∈ keys ∧ k ∉ seen := by
  induction keys generalizing seen with
  | nil => simp [batch]
  | cons x xs ih =>
    rw [batch]
    split <;> simp only [List.mem_cons, ih] <;> grind

theorem uniqueWins (seen keys : List Nat) : (batch seen keys).Nodup := by
  induction keys generalizing seen with
  | nil => simp [batch]
  | cons x xs ih =>
    rw [batch]
    split
    · exact ih _
    · exact List.nodup_cons.mpr ⟨by simp [wonExactly], ih _⟩

private theorem one (k : Nat) (xs : List Nat) (nd : xs.Nodup) (mem : k ∈ xs) :
    xs.count k = 1 := by
  induction xs with
  | nil => simp at mem
  | cons x xs ih =>
    obtain ⟨absent, rest⟩ := List.nodup_cons.mp nd
    by_cases h : x = k
    · subst x
      simp [List.count_eq_zero_of_not_mem absent]
    · have kept := ih rest ((List.mem_cons.mp mem).resolve_left (Ne.symm h))
      simp [h, kept]

theorem returnedOnce (seen keys rows : List Nat) (same : rows.Perm (batch seen keys))
    (k : Nat) : rows.count k = if k ∈ keys ∧ k ∉ seen then 1 else 0 := by
  have nd := (same.nodup_iff).mpr (uniqueWins seen keys)
  have mem := same.mem_iff.trans (wonExactly seen keys k)
  split
  · rename_i h
    exact one k rows nd (mem.mpr h)
  · rename_i h
    exact List.count_eq_zero_of_not_mem (mt mem.mp h)

theorem countInsufficient (predict : List Nat → Nat → Bool) :
    ∃ seen, predict [1,2] (batch seen [1,2]).length ≠ (batch seen [1,2]).contains 1 := by
  cases eq : predict [1,2] 1 with
  | true => exact ⟨[1], by change predict [1,2] 1 ≠ false; simp [eq]⟩
  | false => exact ⟨[2], by change predict [1,2] 1 ≠ true; simp [eq]⟩

#print axioms returnedOnce
#print axioms countInsufficient

-- Separate non-null unique indexes on id and alternate.
structure Entry where
  id : Nat
  alternate : Nat
  payload : Nat
  deriving DecidableEq

def conflicts (a b : Entry) := a.id == b.id || a.alternate == b.alternate

def accept (rows : List Entry) (a : Entry) :=
  if rows.any (conflicts a) then rows else a :: rows

theorem swapExact (rows : List Entry) (a b : Entry) :
    (accept (accept rows a) b).Perm (accept (accept rows b) a) ↔
      rows.any (conflicts a) = true ∨ rows.any (conflicts b) = true ∨
      conflicts a b = false ∨ a = b := by
  have sym : conflicts b a = conflicts a b := by
    apply Bool.eq_iff_iff.mpr
    simp only [conflicts, Bool.or_eq_true, beq_iff_eq]; grind
  by_cases ha : rows.any (conflicts a) = true <;>
    by_cases hb : rows.any (conflicts b) = true <;>
    cases h : conflicts a b <;>
    simp [accept, List.any_cons, ha, hb, sym, h, List.Perm.swap]
  constructor
  · intro p
    have n := p.count_eq a
    apply Classical.byContradiction
    intro ne
    simp [Ne.symm ne] at n
  · rintro rfl; exact .refl _

-- Swapping two rows can change even the final cardinality.
#guard ([⟨1,1,0⟩,⟨2,1,0⟩,⟨1,2,0⟩].foldl accept []).length == 1
#guard ([⟨2,1,0⟩,⟨1,1,0⟩,⟨1,2,0⟩].foldl accept []).length == 2
#print axioms swapExact

theorem preserveSuffix (tail left right : List Entry) (eq : left.Perm right) :
    (tail.foldl accept left).Perm (tail.foldl accept right) := by
  induction tail generalizing left right with
  | nil => exact eq
  | cons a tail ih =>
    apply ih
    have same : left.any (conflicts a) = right.any (conflicts a) := by
      apply Bool.eq_iff_iff.mpr
      simp only [List.any_eq_true, eq.mem_iff]
    unfold accept
    rw [same]
    split
    · exact eq
    · exact .cons a eq

#print axioms preserveSuffix

theorem swapAnywhere (before tail : List Entry) (a b : Entry)
    (free : conflicts a b = false) (rows : List Entry) :
    ((before ++ a :: b :: tail).foldl accept rows).Perm
      ((before ++ b :: a :: tail).foldl accept rows) := by
  simp only [List.foldl_append, List.foldl_cons]
  apply preserveSuffix
  exact (swapExact _ _ _).mpr (Or.inr (Or.inr (Or.inl free)))

example : ¬ ([⟨1,1,0⟩,⟨1,2,0⟩].foldl accept []).Perm
    ([⟨1,2,0⟩,⟨1,1,0⟩].foldl accept []) := by decide

#print axioms swapAnywhere

-- Every processed input has some conflicting row in the resulting table.
theorem saturated (xs rows : List Entry) (x : Entry) (mem : x ∈ xs) :
    ∃ r ∈ xs.foldl accept rows, conflicts x r = true := by
  suffices ∀ ys rs : List Entry, x ∈ ys ∨ rs.any (conflicts x) = true →
      (ys.foldl accept rs).any (conflicts x) = true from
    List.any_eq_true.mp (this xs rows (Or.inl mem))
  intro ys
  induction ys with
  | nil => simp
  | cons y ys ih =>
    intro rs h
    apply ih
    simp only [List.mem_cons] at h
    by_cases later : x ∈ ys
    · exact Or.inl later
    right
    unfold accept
    split <;> grind [conflicts]

def shield (a b x : Entry) :=
  (x.id == a.id || x.id == b.id) &&
  (x.alternate == a.alternate || x.alternate == b.alternate)

theorem shielded (before tail : List Entry) (a b : Entry)
    (hit : before.any (shield a b) = true) (rows : List Entry) :
    ((before ++ a :: b :: tail).foldl accept rows).Perm
      ((before ++ b :: a :: tail).foldl accept rows) := by
  obtain ⟨x, hx, guard⟩ := List.any_eq_true.mp hit
  obtain ⟨r, hr, clash⟩ := saturated before rows x hx
  have dis : conflicts a r = true ∨ conflicts b r = true := by
    simp only [shield, conflicts, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at *
    grind
  simp only [List.foldl_append, List.foldl_cons]
  apply preserveSuffix
  apply (swapExact _ _ _).mpr
  rcases dis with h | h
  · exact Or.inl (List.any_eq_true.mpr ⟨r, hr, h⟩)
  · exact Or.inr (Or.inl (List.any_eq_true.mpr ⟨r, hr, h⟩))

#print axioms shielded

-- Nonnegative subset of the signed database column domains.
def inRange (x : Entry) :=
  x.id < 2^63 ∧ x.alternate < 2^31 ∧ x.payload < 2^31

def admissible (xs : List Entry) :=
  (xs.map Entry.id).Nodup ∧ (xs.map Entry.alternate).Nodup ∧ ∀ x ∈ xs, inRange x

theorem validAfter (xs rows : List Entry) (valid : admissible rows)
    (inputs : ∀ x ∈ xs, inRange x) : admissible (xs.foldl accept rows) := by
  induction xs generalizing rows with
  | nil => exact valid
  | cons x xs ih =>
    apply ih _ _ (fun _ h => inputs _ (by simp [h]))
    unfold accept
    split
    · exact valid
    · rename_i fresh
      have hx := inputs x (by simp)
      simp only [admissible, List.map_cons, List.nodup_cons, List.forall_mem_cons]
      simp only [List.any_eq_true, conflicts, Bool.or_eq_true, beq_iff_eq] at fresh
      unfold admissible at valid
      simp only [List.mem_map]
      grind

#print axioms validAfter

-- accept prepends winners. Reversing an admissible table constructs it
-- without relying on any rejected input.
theorem buildTable (rows : List Entry) (ok : admissible rows) :
    rows.reverse.foldl accept [] = rows := by
  induction rows with
  | nil => rfl
  | cons x xs ih =>
    simp only [admissible, List.map_cons, List.nodup_cons, List.forall_mem_cons] at ok
    have rest : admissible xs := ⟨ok.1.2, ok.2.1.2, ok.2.2.2⟩
    have free : ¬ xs.any (conflicts x) = true := by
      simp only [List.any_eq_true, conflicts, Bool.or_eq_true, beq_iff_eq]
      simp only [List.mem_map] at ok
      grind
    simp [List.reverse_cons, List.foldl_append, ih rest, accept, free]

theorem reachable (rows : List Entry) :
    admissible rows ↔ ∃ inputs : List Entry, (∀ x ∈ inputs, inRange x) ∧ inputs.foldl accept [] = rows := by
  constructor
  · intro ok
    exact ⟨rows.reverse, fun x hx => ok.2.2 x (List.mem_reverse.mp hx), buildTable rows ok⟩
  · rintro ⟨xs, rng, rfl⟩
    exact validAfter xs [] (by simp [admissible]) rng

theorem shortestSetup (inputs rows : List Entry) :
    (inputs.foldl accept rows).length ≤ rows.length + inputs.length := by
  induction inputs generalizing rows with
  | nil => simp
  | cons a tail ih =>
    specialize ih (accept rows a)
    simp only [List.foldl_cons, List.length_cons]
    have step : (accept rows a).length ≤ rows.length + 1 := by
      unfold accept
      split <;> simp
    omega

#print axioms reachable
#print axioms shortestSetup

-- A menu lists independent, repeatable singleton writes.
theorem fromMenu (menu inputs rows : List Entry) (start : rows ⊆ menu)
    (steps : inputs ⊆ menu) : inputs.foldl accept rows ⊆ menu := by
  induction inputs generalizing rows with
  | nil => exact start
  | cons x xs ih =>
    apply ih _ _ (fun _ h => steps (List.mem_cons_of_mem _ h))
    unfold accept
    split
    · exact start
    · exact List.cons_subset.mpr ⟨steps (by simp), start⟩

theorem menuReachable (menu rows : List Entry) :
    admissible rows ∧ rows ⊆ menu ↔
    ∃ inputs : List Entry, inputs ⊆ menu ∧ (∀ x ∈ inputs, inRange x) ∧
      inputs.foldl accept [] = rows := by
  constructor
  · rintro ⟨ok, sub⟩
    exact ⟨rows.reverse, fun _ h => sub (List.mem_reverse.mp h),
      fun x h => ok.2.2 x (List.mem_reverse.mp h), buildTable rows ok⟩
  · rintro ⟨xs, sub, rng, rfl⟩
    exact ⟨validAfter xs [] (by simp [admissible]) rng, fromMenu menu xs [] (by simp) sub⟩

#print axioms menuReachable

def subsets : List Entry → List (List Entry)
  | [] => [[]]
  | x :: xs => subsets xs ++ (subsets xs).map (x :: ·)

theorem filterSubset (menu : List Entry) (p : Entry → Bool) :
    menu.filter p ∈ subsets menu := by
  induction menu with
  | nil => simp [subsets]
  | cons x xs ih =>
    cases h : p x <;> simp [subsets, h, ih]

theorem representative (menu rows : List Entry) (unique : menu.Nodup)
    (ok : admissible rows) (sub : rows ⊆ menu) :
    ∃ t ∈ subsets menu, rows.Perm t := by
  let p := fun x => decide (x ∈ rows)
  have distinct : rows.Nodup :=
    (List.pairwise_map.mp ok.1).imp (fun h eq => h (congrArg Entry.id eq))
  have same : rows.Perm (menu.filter p) := by
    apply (List.perm_ext_iff_of_nodup distinct (List.Pairwise.filter p unique)).mpr
    intro x
    simp only [List.mem_filter, p, decide_eq_true_eq]
    exact ⟨fun h => ⟨sub h, h⟩, And.right⟩
  exact ⟨_, filterSubset menu p, same⟩

theorem menuPreserved (menu left right : List Entry) (unique : menu.Nodup)
    (checked : ∀ t ∈ subsets menu, (t.map Entry.id).Nodup →
      (t.map Entry.alternate).Nodup →
      (left.foldl accept t).Perm (right.foldl accept t))
    (steps : List Entry) (allowed : steps ⊆ menu) (bounds : ∀ x ∈ steps, inRange x) :
    (left.foldl accept (steps.foldl accept [])).Perm
      (right.foldl accept (steps.foldl accept [])) := by
  let rows := steps.foldl accept []
  obtain ⟨ok, sub⟩ := (menuReachable menu rows).mpr ⟨steps, allowed, bounds, rfl⟩
  obtain ⟨t, mem, same⟩ := representative menu rows unique ok sub
  have result := checked _ mem
    ((same.map Entry.id).nodup_iff.mp ok.1)
    ((same.map Entry.alternate).nodup_iff.mp ok.2.1)
  exact (preserveSuffix left _ _ same).trans
    (result.trans (preserveSuffix right _ _ same.symm))

#print axioms menuPreserved

-- A canonical list of winners, without a promise of SQL result order.
def winners (rows : List Entry) : List Entry → List Entry
  | [] => []
  | x :: xs =>
    if rows.any (conflicts x) then winners rows xs
    else x :: winners (x :: rows) xs

theorem splitWinners (rows xs : List Entry) :
    xs.foldl accept rows = (winners rows xs).reverse ++ rows := by
  induction xs generalizing rows with
  | nil => simp [winners]
  | cons x xs ih =>
    cases h : rows.any (conflicts x) <;> simp [accept, winners, h, ih]

theorem sameWinners (rows left right : List Entry) :
    (left.foldl accept rows).Perm (right.foldl accept rows) ↔
    (winners rows left).Perm (winners rows right) := by
  rw [splitWinners, splitWinners, List.perm_append_right_iff]
  have a := List.reverse_perm (winners rows left)
  have b := List.reverse_perm (winners rows right)
  exact ⟨fun h => a.symm.trans (h.trans b), fun h => a.trans (h.trans b.symm)⟩

theorem returningIds (rows left right : List Entry)
    (same : (left.foldl accept rows).Perm (right.foldl accept rows))
    (a b : List Nat)
    (ha : a.Perm ((winners rows left).map Entry.id))
    (hb : b.Perm ((winners rows right).map Entry.id)) :
    a.Perm b ∧ a.length = b.length := by
  have eq := ha.trans ((((sameWinners rows left right).mp same).map Entry.id).trans hb.symm)
  exact ⟨eq, eq.length_eq⟩

theorem firstStable (ids : List Nat) (unique : ids.Nodup) :
    (∀ observed, ids.Perm observed → ids.head? = observed.head?) ↔ ids.length ≤ 1 := by
  match ids with
  | [] => simp
  | [x] => simp
  | x :: y :: tail =>
    have ne : x ≠ y := by simp at unique; exact unique.1.1
    constructor
    · intro all
      have h := all _ (List.Perm.swap y x tail)
      simp [ne] at h
    · simp

#print axioms returningIds
#print axioms firstStable

theorem firstAcross (rows left right : List Entry) (valid : admissible rows)
    (bounds : ∀ x ∈ left, inRange x)
    (same : (left.foldl accept rows).Perm (right.foldl accept rows)) :
    (∀ a b : List Nat, a.Perm ((winners rows left).map Entry.id) →
      b.Perm ((winners rows right).map Entry.id) → a.head? = b.head?) ↔
      (winners rows left).length ≤ 1 := by
  have unique := (validAfter left rows valid bounds).1
  rw [splitWinners, List.map_append] at unique
  have ids := ((List.reverse_perm (winners rows left)).map Entry.id).nodup_iff.mp
    (List.pairwise_append.mp unique).1
  have eq := ((sameWinners rows left right).mp same).map Entry.id
  rw [← List.length_map (f := Entry.id), ← firstStable _ ids]
  constructor
  · intro all b hb
    exact all _ b (.refl _) (hb.symm.trans eq)
  · intro all a b ha hb
    exact (all _ ha.symm).symm.trans (all _ (eq.trans hb.symm))

#print axioms firstAcross

-- A first-row caller additionally requires a bound on all reachable tables.
theorem menuFirstBound (menu left : List Entry) (unique : menu.Nodup)
    (checked : ∀ t ∈ subsets menu, (t.map Entry.id).Nodup →
      (t.map Entry.alternate).Nodup → (winners t left).length ≤ 1)
    (rows : List Entry) (ok : admissible rows) (sub : rows ⊆ menu) :
    (winners rows left).length ≤ 1 := by
  obtain ⟨t, mem, same⟩ := representative menu rows unique ok sub
  have bound := checked _ mem
    ((same.map Entry.id).nodup_iff.mp ok.1)
    ((same.map Entry.alternate).nodup_iff.mp ok.2.1)
  have size := (preserveSuffix left _ _ same).length_eq
  rw [splitWinners, splitWinners, List.length_append, List.length_append,
      List.length_reverse, List.length_reverse, same.length_eq] at size
  rw [Nat.add_right_cancel size]
  exact bound

#print axioms menuFirstBound
end Sigfactory.Outbox
