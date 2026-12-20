namespace Sigfactory.BatchRefill

-- The verdict is the nullable result of Change 2, after validation.
structure Row where
  id : Nat
  verdict : Option Bool

-- Assignment writes carry the ID and whether it was marked delivered.
abbrev Writes := List (Nat × Bool)

def scan : Nat → List Row → Writes
  | 0, _ | _, [] => []
  | n+1, r :: rs =>
    match r.verdict with
    | none => scan (n+1) rs
    | some false => (r.id, true) :: scan (n+1) rs
    | some true => (r.id, false) :: scan n rs

def eligible (r : Row) := if r.verdict == some true then some r.id else none
def queued (w : Nat × Bool) := if w.2 then none else some w.1

theorem exact (n : Nat) (rs : List Row) :
    (scan n rs).filterMap queued = (rs.filterMap eligible).take n := by
  induction rs generalizing n with
  | nil => cases n <;> simp [scan]
  | cons r rs ih =>
    cases n with
    | zero => simp [scan]
    | succ k =>
      rcases r with ⟨id, _ | (_ | _)⟩ <;> simp [scan, eligible, queued, ih]

theorem erase_deferred (n : Nat) (rs : List Row) :
    scan n rs = scan n (rs.filter fun r => r.verdict.isSome) := by
  induction rs generalizing n with
  | nil => simp
  | cons r rs ih =>
    cases n with
    | zero => simp [scan]
    | succ k =>
      rcases r with ⟨id, _ | (_ | _)⟩ <;> simp [scan, ih]

-- Each nonempty page consumes distinct candidates from a finite snapshot.
-- Remaining pages describe a possible continuation even if quota is met.
def refill : Nat → List (List Row) → Writes
  | _, [] => []
  | n, page :: rest =>
    let writes := scan n page
    writes ++ refill (n - (writes.filterMap queued).length) rest

theorem append_scan (n : Nat) (xs ys : List Row) :
    scan n (xs ++ ys) = scan n xs ++ scan (n - ((scan n xs).filterMap queued).length) ys := by
  induction xs generalizing n with
  | nil => cases n <;> simp [scan]
  | cons r rs ih =>
    cases n with
    | zero => simp [scan]
    | succ k =>
      rcases r with ⟨id, _ | (_ | _)⟩ <;> simp [scan, queued, ih]

theorem pages (n : Nat) (ps : List (List Row)) :
    refill n ps = scan n ps.flatten := by
  induction ps generalizing n with
  | nil => cases n <;> rfl
  | cons p ps ih => simp only [refill, ih, List.flatten_cons, append_scan]

theorem fills (n : Nat) (ps : List (List Row)) :
    ((refill n ps).filterMap queued).length = min n (ps.flatten.filterMap eligible).length := by
  rw [pages, exact, List.length_take]

-- A random ordering changes which IDs win but not the quota filled.
theorem order_count (n : Nat) (ps qs : List (List Row))
    (same : ps.flatten.Perm qs.flatten) :
    ((refill n ps).filterMap queued).length = ((refill n qs).filterMap queued).length := by
  rw [fills, fills, (same.filterMap eligible).length_eq]

-- An empty response ends selection. Count only nonempty responses here.
theorem page_bound (ps : List (List Row)) (positive : ∀ p ∈ ps, p ≠ []) :
    ps.length ≤ ps.flatten.length := by
  induction ps with
  | nil => simp
  | cons p ps ih =>
    have h := ih (fun q hq => positive q (List.mem_cons_of_mem p hq))
    have hp : 0 < p.length := by cases p <;> simp_all
    simp only [List.length_cons, List.flatten_cons, List.length_append]
    omega

end Sigfactory.BatchRefill
