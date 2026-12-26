import ApplicationKeys

namespace Sigfactory.ApplicationKeys.VisibleRows

variable {Key Value : Type} [DecidableEq Key]
variable (good : Value → Prop) (made : Key → Value)

/-- The first matching row, with the constructor used only on a miss. -/
def visible (table : Table Key Value) (key : Key) :=
  (table.lookup key).getD (made key)

theorem result (table : Table Key Value) (key : Key) :
    (keep made table key).1 = visible made table key := by
  unfold keep visible
  cases table.lookup key <;> rfl

#print axioms result

/-- Filling on a miss changes no future visible result, even at other keys. -/
theorem unchanged (table : Table Key Value) (key other : Key) :
    visible made (keep made table key).2 other = visible made table other := by
  unfold keep
  cases h : table.lookup key with
  | some => rfl
  | none =>
    by_cases eq : key = other
    · subst other
      simp [visible, h]
    · simp [visible, List.lookup_cons, beq_eq_false_iff_ne.mpr (Ne.symm eq)]

#print axioms unchanged

/-- A step gives the external writes since the preceding read (newest
    first) and the next key read. Stored values are hits, as in keep. -/
abbrev Step (Key Value : Type) := Table Key Value × Key

def reads : Table Key Value → List (Step Key Value) → List Value
  | _, [] => []
  | table, (writes, k) :: rest =>
    let pair := keep made (writes ++ table) k
    pair.1 :: reads pair.2 rest

/-- Only the write history is needed. No internal cache fills. -/
def required : Table Key Value → List (Step Key Value) → Prop
  | _, [] => True
  | table, (writes, k) :: rest =>
    good (visible made (writes ++ table) k) ∧ required (writes ++ table) rest

theorem exactReads (table : Table Key Value) (steps : List (Step Key Value)) :
    (∀ v ∈ reads made table steps, good v) ↔ required good made table steps := by
  suffices ∀ other, (∀ k, visible made table k = visible made other k) →
      ((∀ v ∈ reads made table steps, good v) ↔ required good made other steps) from
    this table (fun _ => rfl)
  induction steps generalizing table with
  | nil => simp [reads, required]
  | cons step rest ih =>
    obtain ⟨writes, key⟩ := step
    intro other same
    have after (k : Key) :
        visible made (writes ++ table) k = visible made (writes ++ other) k := by
      induction writes with
      | nil => exact same k
      | cons row rows prev =>
        obtain ⟨name, val⟩ := row
        by_cases eq : name = k
        · subst name
          simp [visible]
        · simpa [visible, List.lookup_cons, beq_eq_false_iff_ne.mpr (Ne.symm eq)] using prev
    simp only [reads, List.forall_mem_cons, result, after, required]
    exact and_congr_right fun _ => ih _ _ (fun k => (unchanged made _ _ k).trans (after k))

#print axioms exactReads

omit [DecidableEq Key] in
theorem extend (table : Table Key Value) (key : Key) (v : Value) :
    holds good ((key, v) :: table) ↔ holds good table ∧ good v := by
  constructor
  · intro h
    exact ⟨fun row m => h row (.tail _ m), h _ (.head _)⟩
  · rintro ⟨prior, now⟩ row m
    cases m with
    | head => exact now
    | tail _ older => exact prior row older

#print axioms extend

/-- Keeping the original all-rows conclusion forces even hidden rows
    to be good. A constructor at a key already present need not be good. -/
theorem allRows (table : Table Key Value) (key : Key) :
    (good (keep made table key).1 ∧ holds good (keep made table key).2) ↔
    holds good table ∧ (table.lookup key = none → good (made key)) := by
  unfold keep
  cases h : table.lookup key with
  | none =>
    have cons := extend good table key (made key)
    exact ⟨fun ok => ⟨(cons.mp ok.2).1, fun _ => ok.1⟩,
      fun ok => ⟨ok.2 rfl, cons.mpr ⟨ok.1, ok.2 rfl⟩⟩⟩
  | some v =>
    obtain ⟨name, m⟩ := lookup_is_a_row table key v h
    exact ⟨fun ok => ⟨ok.2, by simp⟩, fun ok => ⟨ok.1 _ m, ok.1⟩⟩

#print axioms allRows

theorem original (makes : ∀ key, good (made key)) (table : Table Key Value)
    (before : holds good table) (key : Key) :
    good (keep made table key).1 ∧ holds good (keep made table key).2 :=
  (allRows good made table key).mpr ⟨before, fun _ => makes key⟩

#print axioms original

/-- The table never drops a row. The exact additional obligation is
    on the visible result, which is unchanged by any internal fill. -/
theorem kept (table : Table Key Value) (key : Key) :
    holds good (keep made table key).2 ↔ holds good table ∧ good (visible made table key) := by
  unfold keep visible
  cases h : table.lookup key with
  | none => exact extend good table key (made key)
  | some v =>
    obtain ⟨name, m⟩ := lookup_is_a_row table key v h
    exact ⟨fun ok => ⟨ok, ok _ m⟩, And.left⟩

#print axioms kept

theorem allKeys (keys : List Key) (table : Table Key Value) :
    holds good (keys.foldl (fun held key => (keep made held key).2) table) ↔
      holds good table ∧ ∀ k ∈ keys, good (visible made table k) := by
  induction keys generalizing table with
  | nil => exact ⟨fun h => ⟨h, fun _ m => nomatch m⟩, And.left⟩
  | cons k keys ih =>
    rw [List.foldl_cons, ih, kept]
    constructor
    · rintro ⟨⟨initial, first⟩, rest⟩
      refine ⟨initial, ?_⟩
      intro j m
      cases m with
      | head => exact first
      | tail _ later => rw [← unchanged made table k j]; exact rest j later
    · rintro ⟨initial, all⟩
      refine ⟨⟨initial, all k (.head _)⟩, ?_⟩
      intro j m
      rw [unchanged]
      exact all j (.tail _ m)

#print axioms allKeys

theorem originalReads (makes : ∀ key, good (made key)) (keys : List Key)
    (table : Table Key Value) (before : holds good table) :
    holds good (keys.foldl (fun held key => (keep made held key).2) table) := by
  refine (allKeys good made keys table).mpr ⟨before, fun k _ => ?_⟩
  rw [← result]
  exact (original good made makes table before k).1

#print axioms originalReads

/-- A bad external write hidden before the first read does not
    affect that read. A read between the two writes observes it. -/
theorem orderMatters :
    let made := fun _ : Nat => 3
    let bad := [(0, 3), (1, 3)]
    let repair := [(0, 2)]
    reads made [] [(bad, 1)] = [3] ∧
    reads made [] [(repair ++ bad, 0), ([], 0)] = [2, 2] ∧
    reads made [] [(bad, 0), (repair, 0)] = [3, 2] ∧
    ¬ holds (· = 2) (repair ++ bad) := by
  exact ⟨rfl, rfl, rfl, fun h => (by decide : (3 : Nat) ≠ 2) (h (0, 3) (.tail _ (.head _)))⟩

#print axioms orderMatters

end Sigfactory.ApplicationKeys.VisibleRows
