import BatchRefill

namespace Sigfactory.SqlSelection
open BatchRefill

-- Inputs after repo/state and subscription equality filters. IDs are
-- non-null primary keys. WHERE admits TRUE only (UNKNOWN also fails).
def passes (id : Nat) (xs : List (Option Nat)) : Bool :=
  xs.all fun x => match x with
    | none => false
    | some k => id != k

def pool (fixed : Bool) (ids : List Nat) (xs : List (Option Nat)) (seen : List Nat) :=
  ids.filter fun id => passes id (if fixed then xs.filter Option.isSome else xs) &&
    !(seen.contains id)

theorem poisoned (ids seen : List Nat) (xs : List (Option Nat)) (h : none ∈ xs) :
    pool false ids xs seen = [] := by
  apply List.filter_eq_nil_iff.mpr
  intro id _ ok
  simp [passes] at ok
  exact Bool.false_ne_true (ok.1 none h)

theorem corrected (id : Nat) (ids seen : List Nat) (xs : List (Option Nat)) :
    id ∈ pool true ids xs seen ↔ id ∈ ids ∧ some id ∉ xs ∧ id ∉ seen := by
  simp [pool, passes]
  intro _ _
  constructor
  · intro h hx
    simpa using h (some id) hx
  · rintro h (_ | k) hk
    · exact .inl rfl
    · simp
      intro eq
      exact h (eq ▸ hk)

theorem unchanged (ids seen : List Nat) (xs : List (Option Nat)) (h : none ∉ xs) :
    pool true ids xs seen = pool false ids xs seen := by
  have eq : xs.filter Option.isSome = xs := by
    apply List.filter_eq_self.mpr
    rintro (_ | k) hk
    · exact False.elim (h hk)
    · rfl
  simp [pool, eq]

-- ORDER BY random() can choose any permutation. LIMIT returns its prefix.
def removePage (ids page : List Nat) := ids.filter fun id => !(page.contains id)

theorem next_pool (ids seen page : List Nat) (xs : List (Option Nat)) :
    pool true ids xs (seen ++ page) = removePage (pool true ids xs seen) page := by
  simp [pool, removePage, List.filter_filter, Bool.and_assoc, Bool.and_comm, Bool.and_left_comm]

theorem remaining {ids order : List Nat} (uniq : ids.Nodup) (perm : order.Perm ids) (n : Nat) :
    (removePage ids (order.take n)).Perm (order.drop n) := by
  have nd := perm.symm.nodup uniq
  rw [← List.take_append_drop n order, List.nodup_append] at nd
  have p := perm.symm.filter (fun id => !((order.take n).contains id))
  generalize hp : order.take n = page at *
  have eq : order = page ++ order.drop n := by rw [← hp, List.take_append_drop]
  conv at p => rhs; arg 2; rw [eq]
  rw [List.filter_append, (List.filter_eq_nil_iff (l := page)).mpr (by simp), List.nil_append,
      (List.filter_eq_self (l := order.drop n)).mpr (by
        intro x hx
        simp
        exact fun h => nd.2.2 x h x hx rfl)] at p
  exact p

-- Complete the hypothetical stream even after the assignment quota is met.
inductive Drain (limit : Nat) : List Nat → List (List Nat) → Prop where
  | done : Drain limit [] []
  | step {ids order : List Nat} {rest : List (List Nat)} (positive : 0 < limit) (nonempty : ids ≠ [])
      (perm : order.Perm ids)
      (next : Drain limit (removePage ids (order.take limit)) rest) :
      Drain limit ids (order.take limit :: rest)

theorem complete {n ids ps} (trace : Drain n ids ps) (uniq : ids.Nodup) :
    ps.flatten.Perm ids := by
  induction trace with
  | done => exact .refl _
  | @step ids order rest _ _ perm _ ih =>
    have p := (ih ((List.filter_sublist).nodup uniq)).trans (remaining uniq perm n)
    have h := p.append_left (order.take n)
    rw [List.take_append_drop] at h
    exact h.trans perm

theorem sql_fills {n ids ps} (trace : Drain n ids ps) (uniq : ids.Nodup)
    (row : Nat → Row) :
    ((refill n (ps.map (List.map row))).filterMap queued).length =
      min n ((ids.map row).filterMap eligible).length := by
  rw [fills, ← List.map_flatten]
  rw [(((complete trace uniq).map row).filterMap eligible).length_eq]

theorem progress {ids order : List Nat} (uniq : ids.Nodup) (perm : order.Perm ids)
    (nonempty : ids ≠ []) {n : Nat} (pos : 0 < n) :
    (removePage ids (order.take n)).length < ids.length := by
  have hp : 0 < ids.length := by cases ids <;> simp_all
  rw [(remaining uniq perm n).length_eq, List.length_drop, perm.length_eq]
  omega

-- Check an observed result without predicting PostgreSQL's random order.
def pageMatches (ids page : List Nat) (limit : Nat) : Bool :=
  decide ((page ++ removePage ids page).Perm ids) &&
    decide (page.length = min limit ids.length)

theorem witness {ids page : List Nat} {limit : Nat} (ok : pageMatches ids page limit = true) :
    ∃ order : List Nat, order.Perm ids ∧ order.take limit = page := by
  simp only [pageMatches, Bool.and_eq_true, decide_eq_true_eq] at ok
  refine ⟨_, ok.1, ?_⟩
  have len := ok.1.length_eq
  rw [List.length_append] at len
  by_cases h : limit ≤ ids.length
  · have e := ok.2.trans (Nat.min_eq_left h)
    rw [← e, List.take_left]
  · have e : removePage ids page = [] := List.length_eq_zero_iff.mp (by omega)
    rw [e, List.append_nil, List.take_of_length_le (by omega)]

-- Projection of the fixed SQL fixture, including NULL equality and other scopes.
def fixture (fixed : Bool) (blocked : List Nat) (poison : Bool) (seen : List Nat) :=
  let issues : List (Nat × Option Nat × Option String) :=
    [(1, some 7, some "open"), (2, some 7, some "open"), (3, some 7, some "open"),
     (4, some 8, some "open"), (5, some 7, some "closed"), (6, none, some "open"),
     (7, some 7, none)]
  let assignments : List (Option Nat × Option Nat) :=
    [(some 9, none), (some 9, some 1), (none, some 2)] ++
    blocked.map (fun id => (some 8, some id)) ++ (if poison then [(some 8, none)] else [])
  pool fixed ((issues.filter fun r => r.2 == (some 7, some "open")).map Prod.fst)
    ((assignments.filter fun a => a.1 == some 8).map Prod.snd) seen

-- The chooser can depend on every previous result. No distributional premise.
theorem run_exists (ids : List Nat) (xs : List (Option Nat)) (unique : ids.Nodup)
    (limit : Nat) (positive : 0 < limit)
    (choose : List Nat → List Nat → List Nat)
    (random : ∀ seen candidates, (choose seen candidates).Perm candidates)
    (seen : List Nat) :
    ∃ ps, Drain limit (pool true ids xs seen) ps := by
  let candidates := pool true ids xs seen
  have uniq : candidates.Nodup := List.filter_sublist.nodup unique
  by_cases empty : candidates = []
  · change ∃ ps, Drain limit candidates ps
    rw [empty]
    exact ⟨[], .done⟩
  let order := choose seen candidates
  have perm := random seen candidates
  have dec := progress uniq perm empty positive
  obtain ⟨rest, trace⟩ := run_exists ids xs unique limit positive choose random
    (seen ++ order.take limit)
  rw [next_pool] at trace
  exact ⟨_, .step positive empty perm trace⟩
termination_by (pool true ids xs seen).length
decreasing_by
  rw [next_pool]
  exact dec

end Sigfactory.SqlSelection
