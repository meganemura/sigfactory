-- An assessment can choose its next lookup from the previous answer.
-- Missing and ambiguous definitions are ordinary answers.
namespace Incremental

variable {K A R : Type}

inductive Check (K A R : Type) where
  | done (result : R)
  | read (key : K) (next : A → Check K A R)

structure Entry (K A R : Type) where
  result : R
  reads : List (K × A)

def run (env : K → A) : Check K A R → Entry K A R
  | .done r => ⟨r, []⟩
  | .read k next =>
    let rest := run env (next (env k))
    ⟨rest.result, (k, env k) :: rest.reads⟩

variable [DecidableEq A]

def agrees (env : K → A) (trace : List (K × A)) : Bool :=
  trace.all fun (k, a) => decide (env k = a)

theorem agrees_iff (env : K → A) (trace : List (K × A)) :
    agrees env trace = true ↔ ∀ k a, (k, a) ∈ trace → env k = a := by
  simp [agrees, List.all_eq_true, Prod.forall]

-- The old path suffices. Agreement forces each continuation to be identical.
theorem replay (old fresh : K → A) (q : Check K A R)
    (ok : agrees fresh (run old q).reads = true) : run old q = run fresh q := by
  induction q with
  | done => rfl
  | read k next ih =>
    simp [run, agrees] at ok
    have tail := ih (old k) ((agrees_iff _ _).mpr ok.2)
    simp only [run, ok.1, tail]

theorem recorded (env : K → A) (q : Check K A R) :
    agrees env (run env q).reads = true := by
  induction q with
  | done => rfl
  | read k next ih => simpa [run, agrees] using ih (env k)

-- Exact for the full trace. The final result alone could still coincide.
theorem reuse_iff (old fresh : K → A) (q : Check K A R) :
    agrees fresh (run old q).reads = true ↔ run old q = run fresh q := by
  refine ⟨replay old fresh q, ?_⟩
  intro h
  rw [h]
  exact recorded fresh q

def refresh (env : K → A) (q : Check K A R) (cached : Option (Entry K A R)) :=
  match cached with
  | none => run env q
  | some e => if agrees env e.reads then e else run env q

-- Each key can have a different last assessment time. Uncached keys
-- include new methods and checks deliberately excluded from reuse.
def Valid (q : Check K A R) (cached : Option (Entry K A R)) : Prop :=
  ∀ e, cached = some e → ∃ old, run old q = e

theorem refresh_eq (env : K → A) (q : Check K A R) (cached : Option (Entry K A R))
    (valid : Valid q cached) : refresh env q cached = run env q := by
  cases cached with
  | none => rfl
  | some e =>
    obtain ⟨old, rfl⟩ := valid e rfl
    simp only [refresh]
    split
    · apply replay
      assumption
    · rfl

theorem rows_eq (env : K → A) (checks : K → Check K A R)
    (cache : K → Option (Entry K A R)) (keys : List K)
    (valid : ∀ k, Valid (checks k) (cache k)) :
    keys.map (fun k => (k, refresh env (checks k) (cache k))) =
    keys.map (fun k => (k, run env (checks k))) := by
  simp only [fun k => refresh_eq env (checks k) (cache k) (valid k)]

-- An absent definition can later appear without any successful proof edge.
def lookup : Check Nat (Option Nat) Nat :=
  .read 0 fun a => match a with
    | none => .done 0
    | some k => .read k fun b => .done (b.getD 0)

theorem missed_edge :
    let before := fun _ : Nat => (none : Option Nat)
    let after := fun _ : Nat => some 1
    agrees after [] = true ∧
    agrees after (run before lookup).reads = false ∧
    (run before lookup).result ≠ (run after lookup).result := by decide

#print axioms rows_eq
#print axioms reuse_iff
#print axioms missed_edge
-- Session stores a map of distinct keys and fingerprints. Extra reads
-- (including the method itself) can only cause additional rechecks.
theorem compact_replay {F : Type} [DecidableEq F]
    (old fresh : K → A) (q : Check K A R)
    (oldFP newFP : K → F) (keys : List K)
    (covers : ∀ k a, (k, a) ∈ (run old q).reads → k ∈ keys)
    (faithful : ∀ k ∈ keys, newFP k = oldFP k → fresh k = old k)
    (ok : agrees newFP (keys.map fun k => (k, oldFP k)) = true) :
    run old q = run fresh q := by
  apply replay
  rw [agrees_iff]
  intro k a read
  have hit := covers k a read
  have equal := (agrees_iff _ _).mp ok k (oldFP k) (List.mem_map.mpr ⟨k, hit, rfl⟩)
  exact (faithful k hit equal).trans ((agrees_iff _ _).mp (recorded old q) k a read)

#print axioms compact_replay

structure Snapshot (K F R : Type) where
  result : R
  saved : List (K × F)

variable {F : Type} [DecidableEq F]

-- A saved entry may come from any earlier run. Its saved pairs must
-- represent that run and cover every key observed in it.
def Origin (q : Check K A R) (env : K → A) (fp : K → F)
    (snapshot : Snapshot K F R) : Prop :=
  ∃ (old : K → A) (oldFP : K → F) (keys : List K),
    snapshot.result = (run old q).result ∧
    snapshot.saved = keys.map (fun k => (k, oldFP k)) ∧
    (∀ k a, (k, a) ∈ (run old q).reads → k ∈ keys) ∧
    (∀ k ∈ keys, fp k = oldFP k → env k = old k)

def assess (q : Check K A R) (env : K → A) (fp : K → F)
    (cache : Option (Snapshot K F R)) : R :=
  match cache with
  | some e => if agrees fp e.saved then e.result else (run env q).result
  | none => (run env q).result

theorem compact_rows_eq (checks : K → Check K A R) (env : K → A) (fp : K → F)
    (cache : K → Option (Snapshot K F R)) (keys : List K)
    (valid : ∀ k e, cache k = some e → Origin (checks k) env fp e) :
    keys.map (fun k => (k, assess (checks k) env fp (cache k))) =
    keys.map (fun k => (k, (run env (checks k)).result)) := by
  apply List.map_congr_left
  intro k _
  cases h : cache k with
  | none => rfl
  | some e =>
    obtain ⟨old, oldFP, ks, result, saved, covers, faithful⟩ := valid k e h
    simp only [assess, saved]
    split
    · next ok =>
        rw [result, compact_replay old env (checks k) oldFP fp ks covers faithful ok]
    · rfl

#print axioms compact_rows_eq

-- Operational recorder. A lookup appends its key before branching on
-- the answer. The recorder has no access to run's reference trace.
def capture (env : K → A) : Check K A R → List K → R × List K
  | .done r, seen => (r, seen)
  | .read k next, seen => capture env (next (env k)) (seen ++ [k])

omit [DecidableEq A] in
theorem capture_exact (env : K → A) (q : Check K A R) (seen : List K) :
    capture env q seen = ((run env q).result, seen ++ (run env q).reads.map Prod.fst) := by
  induction q generalizing seen with
  | done => simp [capture, run]
  | read k next ih => simp [capture, run, ih, List.append_assoc]

-- The cache stores one answer per key. Reordering and deduplication are
-- allowed if they preserve membership. The root is always registered.
def snapshot (q : Check K A R) (root : K) (env : K → A) (fp : K → F)
    (compact : List K → List K) : Snapshot K F R :=
  let (result, reads) := capture env q [root]
  ⟨result, (compact reads).map fun k => (k, fp k)⟩

omit [DecidableEq A] [DecidableEq F] in
theorem captured_origin (q : Check K A R) (root : K) (old fresh : K → A)
    (oldFP newFP : K → F) (compact : List K → List K)
    (keeps : ∀ xs k, k ∈ xs → k ∈ compact xs)
    (faithful : ∀ k, newFP k = oldFP k → fresh k = old k) :
    Origin q fresh newFP (snapshot q root old oldFP compact) := by
  simp only [snapshot, capture_exact]
  refine ⟨old, oldFP, compact ([root] ++ (run old q).reads.map Prod.fst), rfl, rfl, ?_, ?_⟩
  · intro k a h
    exact keeps _ _ (List.mem_append_right _ (List.mem_map.mpr ⟨(k, a), h, rfl⟩))
  · exact fun k _ => faithful k

#print axioms captured_origin

-- Different methods may have been captured on different runs. Build the
-- cache from those runs rather than assuming an Origin witness per row.
theorem captured_rows_eq [DecidableEq K] (checks : K → Check K A R)
    (fresh : K → A) (fp : A → F)
    (history : K → Option (K → A)) (keys : List K)
    (faithful : ∀ k old, history k = some old → ∀ i, fp (fresh i) = fp (old i) → fresh i = old i) :
    let cache := fun k => (history k).map fun old =>
      snapshot (checks k) k old (fp ∘ old) List.eraseDups
    keys.map (fun k => (k, assess (checks k) fresh (fp ∘ fresh) (cache k))) =
    keys.map (fun k => (k, (run fresh (checks k)).result)) := by
  intro cache
  apply compact_rows_eq
  intro k e h
  unfold cache at h
  obtain ⟨old, previous, rfl⟩ := Option.map_eq_some_iff.mp h
  exact captured_origin _ _ _ _ _ _ _ (fun _ _ hit => List.mem_eraseDups.mpr hit)
    (faithful k old previous)

#print axioms captured_rows_eq

-- The context is a separate cache input even when the method is unchanged.
-- The Bool fields summarize checks performed outside this model.
namespace JoinContext

structure Context where
  reviewedSource : Bool
  inclusions : Nat
  standardCore : Bool
  deriving DecidableEq

def accepts (member : Bool) (c : Context) : Bool :=
  member && c.reviewedSource && decide (c.inclusions = 1) && c.standardCore

inductive Input where
  | member (valid : Bool)
  | context (value : Context)
  deriving DecidableEq

def inputs (member : Bool) (c : Context) : Bool → Input
  | false => .member member
  | true => .context c

def check : Check Bool Input Bool :=
  .read false fun m => .read true fun c =>
    .done (match m, c with
      | .member b, .context x => accepts b x
      | _, _ => false)

theorem tracked (before after : Bool) (old fresh : Context)
    (ok : agrees (inputs after fresh) (run (inputs before old) check).reads = true) :
    accepts before old = accepts after fresh :=
  congrArg Entry.result (replay _ _ _ ok)

theorem member_only_misses_removal :
    let old : Context := ⟨true, 1, true⟩
    let fresh : Context := ⟨true, 0, true⟩
    agrees (inputs true fresh) [(false, .member true)] = true ∧
    agrees (inputs true fresh) (run (inputs true old) check).reads = false ∧
    accepts true old ≠ accepts true fresh := by decide

#print axioms tracked
#print axioms member_only_misses_removal
end JoinContext
end Incremental
