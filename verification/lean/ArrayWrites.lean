import YieldSource

namespace Sigfactory.ArrayWrites

-- Values are type tags. Zero denotes Ruby nil. The target is the
-- resolved array identity at the write, never a variable name.
inductive Op where
  | push (tag : Nat)
  | put (index tag : Nat)
  | shift
  | clear

abbrev Event := Nat × Op

def update (xs : List Nat) : Op → List Nat
  | .push t => xs ++ [t]
  | .put i t => xs.take i ++ List.replicate (i - xs.length) 0 ++ t :: xs.drop (i+1)
  | .shift => xs.drop 1
  | .clear => []

def permitted (p : Nat → Bool) (size : Nat) : Op → Bool
  | .push t => p t
  | .put i t => (decide (i ≤ size) || p 0) && p t
  | .shift | .clear => true

theorem preserves_iff (p : Nat → Bool) (xs : List Nat) (op : Op)
    (initial : xs.all p = true) :
    (update xs op).all p = true ↔ permitted p xs.length op = true := by
  have take (n : Nat) : (xs.take n).all p = true :=
    List.all_eq_true.mpr fun _ h => List.all_eq_true.mp initial _ (List.mem_of_mem_take h)
  have drop (n : Nat) : (xs.drop n).all p = true :=
    List.all_eq_true.mpr fun _ h => List.all_eq_true.mp initial _ (List.mem_of_mem_drop h)
  cases op with
  | put i t => simp [update, permitted, List.all_append, take, drop, Nat.sub_eq_zero_iff_le]
  | shift => exact iff_of_true (drop 1) rfl
  | _ => simp [update, permitted, initial]

def step (id : Nat) (xs : List Nat) (e : Event) :=
  if e.1 = id then update xs e.2 else xs

def snapshots (id : Nat) (xs : List Nat) : List Event → List (List Nat)
  | [] => [xs]
  | e :: rest => xs :: snapshots id (step id xs e) rest

def check (p : Nat → Bool) (id : Nat) (xs : List Nat) : List Event → Bool
  | [] => true
  | e :: rest => (e.1 != id || permitted p xs.length e.2) &&
      check p id (step id xs e) rest

theorem invariant (p : Nat → Bool) (id : Nat) (xs : List Nat) (events : List Event)
    (initial : xs.all p = true) (ok : check p id xs events = true) :
    ∀ ys ∈ snapshots id xs events, ys.all p = true := by
  induction events generalizing xs with
  | nil => simpa [snapshots] using (List.all_eq_true.mp initial)
  | cons e rest ih =>
    obtain ⟨valid,more⟩ := Bool.and_eq_true_iff.mp ok
    rw [snapshots, List.forall_mem_cons]
    refine ⟨initial, ih _ ?_ more⟩
    unfold step
    split
    · apply (preserves_iff _ _ _ initial).mpr
      simp_all
    · exact initial

theorem yields (p : Nat → Bool) (id : Nat) (xs : List Nat) (events : List Event)
    (initial : xs.all p = true) (ok : check p id xs events = true) :
    ∀ x ∈ YieldSource.scan 0 (snapshots id xs events), p x = true :=
  YieldSource.scan_safe _ _ _ fun ys mem =>
    List.all_eq_true.mp (invariant p id xs events initial ok ys mem)

-- Multiple writes may occur between reads. A repeated snapshot is fine.
theorem reads_safe (p : Nat → Bool) (id : Nat) (xs : List Nat) (events : List Event)
    (initial : xs.all p = true) (ok : check p id xs events = true)
    (reads : List (List Nat)) (covered : ∀ ys ∈ reads, ys ∈ snapshots id xs events) :
    ∀ x ∈ YieldSource.scan 0 reads, p x = true :=
  YieldSource.scan_safe _ _ _ fun ys mem =>
    List.all_eq_true.mp (invariant p id xs events initial ok ys (covered ys mem))

#print axioms reads_safe
-- Standard Array#+ produces a fresh outer array with both sequences.
theorem concat_iff (p : Nat → Bool) (left right : List Nat) :
    (left ++ right).all p = true ↔ left.all p = true ∧ right.all p = true := by
  simp only [List.all_append, Bool.and_eq_true]

theorem concat_reads (p : Nat → Bool) (fresh : Nat) (left right : List Nat)
    (events : List Event) (a : left.all p = true) (b : right.all p = true)
    (ok : check p fresh (left ++ right) events = true)
    (reads : List (List Nat))
    (covered : ∀ ys ∈ reads, ys ∈ snapshots fresh (left ++ right) events) :
    ∀ x ∈ YieldSource.scan 0 reads, p x = true :=
  reads_safe p fresh _ events ((concat_iff p left right).mpr ⟨a,b⟩) ok reads covered

#print axioms concat_reads
#print axioms preserves_iff
#print axioms yields
end Sigfactory.ArrayWrites
