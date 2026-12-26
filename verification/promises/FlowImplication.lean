import Promises

namespace Sigfactory.Promises.Flow

/-- The promises checked on a run, with the original alias and guard semantics. -/
def Safe (lines : Lines) (names : Names) (code : List Op) (input : Inputs) : Prop :=
  ∀ e ∈ run input names code, keeps lines e

def index : Source → Nat
  | .known _ => 0
  | .outside n | .optional n _ => n

variable {a b : Lines} {names : Names} {code : List Op}

/-- Reserve 0 and 1 for nil and false. All larger classes outside
    the mentioned unions have the same observable behavior. -/
def Bound (lines : Lines) (ts : List Transfer) (k : Nat) : Prop :=
  ∀ t ∈ ts, ∀ ty, lines t.place.slot = some ty → ∀ c ∈ ty, c < k

def limit (lines : Lines) (ts : List Transfer) :=
  ((1 :: ts.flatMap (fun t => (lines t.place.slot).getD [])).max (by simp)).succ

theorem enough (lines : Lines) (ts : List Transfer) : Bound lines ts (limit lines ts) := by
  intro t m ty h c hc
  have mem : c ∈ ts.flatMap (fun t => (lines t.place.slot).getD []) :=
    List.mem_flatMap.mpr ⟨t, m, by simpa [h]⟩
  exact Nat.lt_succ_of_le (List.le_max_of_mem (List.mem_cons_of_mem 1 mem))

#print axioms enough

def accepts (lines : Lines) (t : Transfer) (input : Inputs) :=
  ∀ e ∈ deliver input t, keeps lines e

theorem cap {x y k : Nat} (h : min x k = min y k) : x = y ∨ k ≤ x ∧ k ≤ y := by
  omega

#print axioms cap

theorem clipped {k : Nat} (big : 1 < k) {t : Transfer}
    (bound : ∀ ty, a t.place.slot = some ty → ∀ c ∈ ty, c < k)
    {u v : Inputs} (eq : min (u (index t.source)) k = min (v (index t.source)) k) :
    accepts a t u ↔ accepts a t v := by
  have same : min (read u t.source) k = min (read v t.source) k := by
    cases h : t.source <;> simp [h, index] at eq <;> simp [read, eq]
    rcases cap eq with he | ⟨hx, hy⟩
    · simp [he]
    · simp [Nat.ne_of_gt (Nat.lt_of_lt_of_le (Nat.zero_lt_of_lt big) hx),
        Nat.ne_of_gt (Nat.lt_of_lt_of_le (Nat.zero_lt_of_lt big) hy)]
  by_cases equal : read u t.source = read v t.source
  · simp only [accepts, deliver, equal]
  obtain ⟨hu, hv⟩ := (cap same).resolve_left equal
  have out (x : Inputs) (hx : k ≤ read x t.source) :
      accepts a t x ↔ a t.place.slot = none := by
    have ht : truth (read x t.source) = true := by simp [truth, Nat.lt_of_lt_of_le big hx]
    cases h : a t.place.slot with
    | none => simp [accepts, deliver, ht, keeps, h]
    | some ty =>
      have missing : read x t.source ∉ ty := fun m => Nat.not_lt_of_ge hx (bound ty h _ m)
      simp [accepts, deliver, ht, keeps, h, missing]
  exact (out u hu).trans (out v hv).symm

#print axioms clipped

/-- All transfers reading one input must accept the same choice.
    A constant source may be grouped with index zero since it ignores it. -/
def AtIndex (lines : Lines) (ts : List Transfer) (i : Nat) (v : Cls) : Prop :=
  ∀ t ∈ ts, index t.source = i → accepts lines t (fun _ => v)

theorem byIndex {input : Inputs} {k : Nat} (big : 1 < k)
    (bound : Bound a (plan names code) k) :
    Safe a names code input ↔
    ∀ t ∈ plan names code, AtIndex a (plan names code) (index t.source)
      (min (input (index t.source)) k) := by
  constructor
  · intro safe t _ u m eq
    apply (clipped (u := input) big (bound u m) (by simp [eq, Nat.min_assoc])).mp
    intro e arrived
    apply safe
    rw [execution]
    exact List.mem_flatMap.mpr ⟨u, m, arrived⟩
  · intro ok e seen
    rw [execution] at seen
    obtain ⟨t, m, arrived⟩ := List.mem_flatMap.mp seen
    exact (clipped (u := input) (v := fun _ => min (input (index t.source)) k)
      big (bound t m) (by simp [Nat.min_assoc])).mpr (ok t m t m rfl) e arrived

#print axioms byIndex

def Feasible (lines : Lines) (ts : List Transfer) (k : Nat) : Prop :=
  ∀ t ∈ ts, ∃ v ∈ List.range (k + 1), AtIndex lines ts (index t.source) v

/-- Assemble witnesses independently, with a prescribed choice at one
    index. Unused indices need no witness. -/
theorem assemble {ts : List Transfer} {k : Nat} (ok : Feasible a ts k)
    {i v : Nat} (small : v ≤ k) (valid : AtIndex a ts i v) :
    ∃ input : Inputs, input i = v ∧
      ∀ t ∈ ts, AtIndex a ts (index t.source) (min (input (index t.source)) k) := by
  have each (j : Nat) : ∃ c : Nat, c ≤ k ∧ AtIndex a ts j c := by
    by_cases used : ∃ t ∈ ts, index t.source = j
    · obtain ⟨t, m, rfl⟩ := used
      obtain ⟨c, mc, good⟩ := ok t m
      exact ⟨c, Nat.le_of_lt_succ (List.mem_range.mp mc), good⟩
    · exact ⟨0, Nat.zero_le _, fun t m h => (used ⟨t, m, h⟩).elim⟩
  refine ⟨fun j => if j = i then v else Classical.choose (each j), by simp, ?_⟩
  intro t _
  dsimp only
  split
  next eq => rwa [eq, Nat.min_eq_left small]
  next =>
    obtain ⟨le, good⟩ := Classical.choose_spec (each (index t.source))
    rwa [Nat.min_eq_left le]

#print axioms assemble

/-- Exact finite test, including inconsistent premises. No enumeration
    of tuples of inputs or assumption that a baseline run is available. -/
theorem finiteChanges {k : Nat} (big : 1 < k)
    (left : Bound a (plan names code) k) (right : Bound b (plan names code) k) :
    (∀ input, Safe a names code input → Safe b names code input) ↔
    (Feasible a (plan names code) k →
      ∀ t ∈ plan names code, ∀ v ∈ List.range (k + 1),
        AtIndex a (plan names code) (index t.source) v →
        AtIndex b (plan names code) (index t.source) v) := by
  constructor
  · intro implication ok t m v hv valid
    have small := Nat.le_of_lt_succ (List.mem_range.mp hv)
    obtain ⟨input, he, good⟩ := assemble ok small valid
    have result := (byIndex big right).mp (implication input ((byIndex big left).mpr good)) t m
    rwa [he, Nat.min_eq_left small] at result
  · intro check input safe
    have good := (byIndex big left).mp safe
    have small (i : Nat) : min (input i) k ∈ List.range (k + 1) :=
      List.mem_range.mpr (Nat.lt_succ_of_le (Nat.min_le_right _ _))
    have ok : Feasible a (plan names code) k := fun t m => ⟨_, small _, good t m⟩
    exact (byIndex big right).mpr (fun t m => check ok t m _ (small _) (good t m))

#print axioms finiteChanges

/-- Compute one cutoff for both sides directly from the plan. -/
def cutoff (a b : Lines) (ts : List Transfer) :=
  max 2 (max (limit a ts) (limit b ts))

theorem finiteTest :
    (∀ input, Safe a names code input → Safe b names code input) ↔
    let ts := plan names code
    let k := cutoff a b ts
    Feasible a ts k → ∀ t ∈ ts, ∀ v ∈ List.range (k + 1),
      AtIndex a ts (index t.source) v → AtIndex b ts (index t.source) v := by
  let ts := plan names code
  apply finiteChanges (k := cutoff a b ts)
  · exact Nat.lt_of_lt_of_le (by decide : 1 < 2) (Nat.le_max_left _ _)
  · intro t m ty line c mem
    exact Nat.lt_of_lt_of_le (enough a ts t m ty line c mem)
      (Nat.le_trans (Nat.le_max_left _ _) (Nat.le_max_right _ _))
  · intro t m ty line c mem
    exact Nat.lt_of_lt_of_le (enough b ts t m ty line c mem)
      (Nat.le_trans (Nat.le_max_right _ _) (Nat.le_max_right _ _))

#print axioms finiteTest

end Sigfactory.Promises.Flow

namespace Sigfactory.Promises.Flow.Forward

def linesAt (slot : Slot) (ty : Ty) : Lines := fun s => if s = slot then some ty else none
def arg := linesAt (.argument 0 0) [2]
def blockArg := linesAt (.yielded 1 0) [2, 3]
def sendOn (i : Nat) : List Op :=
  [.call 0 0 [.outside 0], .block 1 1 [.outside i] (.known 0)]

theorem strict :
    (∀ input, Safe arg id (sendOn 0) input → Safe blockArg id (sendOn 0) input) ∧
    (∃ input, Safe blockArg id (sendOn 0) input ∧ ¬ Safe arg id (sendOn 0) input) ∧
    (∃ input, Safe arg id (sendOn 1) input ∧ ¬ Safe blockArg id (sendOn 1) input) := by
  refine ⟨?_, ⟨fun _ => 3, ?_⟩, ⟨fun i => if i = 0 then 2 else 4, ?_⟩⟩
  all_goals simp [Safe, sendOn, arg, blockArg, linesAt, run, transfers, numbered,
    List.zipIdx, deliver, read, keeps]
  exact fun _ h => Or.inl h

#print axioms strict

end Sigfactory.Promises.Flow.Forward
