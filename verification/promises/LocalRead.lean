import Promises

namespace Sigfactory.Promises.LocalRead

/-- Identity is needed here. A stored event alone records only the class
    of its receiver. A deletion is an update to none. -/
structure Update where
  owner : Obj
  field : Var
  value : Option Obj

def finish (s : State) : List Update → State
  | [] => s
  | w :: ws => finish (s.put w.owner w.field w.value) ws

/-- The outer option distinguishes no update from an explicit deletion. -/
def latest (o : Obj) (x : Var) : List Update → Option (Option Obj)
  | [] => none
  | w :: ws => (latest o x ws).or
      (if o = w.owner ∧ x = w.field then some w.value else none)

def visible (s : State) (ws : List Update) (o : Obj) (x : Var) :=
  (latest o x ws).getD (s.store o x)

theorem lookup (s : State) (ws : List Update) (o : Obj) (x : Var) :
    (finish s ws).store o x = visible s ws o x := by
  induction ws generalizing s with
  | nil => rfl
  | cons w ws ih =>
    rw [finish, ih]
    unfold visible
    rw [latest]
    cases latest o x ws <;> by_cases h : o = w.owner ∧ x = w.field <;>
      simp [State.put, Option.or, h]

#print axioms lookup

/-- This segment of writes and removals can actually be performed by
    unread code in Run. It need not be possible in a particular app. -/
theorem realizable (p : Program) (s : State) (f : Frame) (site : Site)
    (ws : List Update) (o : Obj) :
    ∃ trace, Run p s f (.unread site) trace (finish s ws) (some o) := by
  induction ws generalizing s with
  | nil => exact ⟨[], .unread⟩
  | cons w ws ih =>
    obtain ⟨owner, field, _ | value⟩ := w
    · obtain ⟨t, run⟩ := ih (s.put owner field none)
      exact ⟨_, .unreadWipe run⟩
    · obtain ⟨t, run⟩ := ih (s.put owner field (some value))
      exact ⟨_, .unreadStore run⟩

#print axioms realizable

def observe (p : Program) (s : State) (o : Obj) (x : Var) : Seen :=
  match s.store o x with
  | none => p.nothing
  | some v => s.seen v

/-- Only the last update of the field and the presence of each required
    field of the resulting object matter. No assumption about all stores. -/
def needed (p : Program) (pr : Promises) (s : State) (ws : List Update)
    (o : Obj) (x : Var) (ty : Ty) : Prop :=
  match visible s ws o x with
  | none => Has p pr p.nothing ty
  | some v => Kind p v.cls ty ∧
      ∀ y ∈ pr.full v.cls, (visible s ws v y).isSome = true

theorem exactRead (p : Program) (pr : Promises) (s : State) (ws : List Update)
    (o : Obj) (x : Var) (ty : Ty) :
    Has p pr (observe p (finish s ws) o x) ty ↔ needed p pr s ws o x ty := by
  unfold observe needed
  rw [lookup]
  cases visible s ws o x <;> simp [Has, Full, State.seen, lookup]

#print axioms exactRead

open Shop (one user guest)
open Page (page atUser written)

def set (c : Cls) : Update := ⟨one page, atUser, some (one c)⟩
def testProgram := Page.program (.self)
def check (ws : List Update) (pr : Promises := written) :=
  needed testProgram pr testProgram.start ws (one page) atUser [user]

theorem repaired :
    ¬ check [set guest] ∧ check [set guest, set user] ∧
    ¬ check [set user, set guest] ∧
    ¬ check [set user, ⟨one page, atUser, none⟩] ∧
    check [set user, ⟨⟨1, page⟩, atUser, some (one guest)⟩] := by
  simp [check, needed, visible, latest, Option.or, set, one, testProgram, Page.program,
    written, Kind, Has, Full, Program.nothing, guest, user, page, Page.vip, Shop.nothing]

#print axioms repaired

def requiresField : Promises := { written with full := fun _ => [1] }

theorem throughAlias :
    check [set user, ⟨one user, 1, some (one guest)⟩] requiresField ∧
    ¬ check [set user, ⟨one user, 1, some (one guest)⟩, ⟨one user, 1, none⟩] requiresField := by
  simp [check, needed, visible, latest, Option.or, set, one, testProgram, Page.program,
    requiresField, Kind, guest, user, page, atUser, Page.vip]

#print axioms throughAlias

/-- For an unknown incoming store, a read needs an update of its own
    and must pass on the empty store. No other incoming store is needed. -/
theorem anyStart (p : Program) (pr : Promises) (ws : List Update)
    (o : Obj) (x : Var) (ty : Ty) :
    (∀ s, Has p pr (observe p (finish s ws) o x) ty) ↔
      (latest o x ws).isSome = true ∧ needed p pr p.start ws o x ty := by
  simp only [exactRead]
  constructor
  · intro all
    refine ⟨?_, all p.start⟩
    cases h : latest o x ws with
    | some => rfl
    | none =>
      let classes := 0 :: (ty ++ p.above.map Prod.fst)
      let c := (classes.max (by simp [classes])).succ
      let s := p.start.put o x (some ⟨0, c⟩)
      have k := all s
      simp only [needed, visible, h, Option.getD, s, State.put, and_self,
        ite_true] at k
      obtain ⟨b, mem, eq | sub⟩ := k.1
      · have inside : c ∈ classes :=
          List.mem_cons_of_mem _ (List.mem_append_left _ (eq.symm ▸ mem))
        exact absurd (List.le_max_of_mem inside) (Nat.not_succ_le_self _)
      · have inside : c ∈ classes :=
          List.mem_cons_of_mem _ (List.mem_append_right _ (List.mem_map.mpr ⟨(c,b), sub, rfl⟩))
        exact absurd (List.le_max_of_mem inside) (Nat.not_succ_le_self _)
  · rintro ⟨updated, empty⟩ s
    unfold needed visible at empty ⊢
    cases h : latest o x ws with
    | none => simp [h] at updated
    | some value =>
      rw [h] at empty
      cases value with
      | none => exact empty
      | some v =>
        refine ⟨empty.1, ?_⟩
        intro y m
        have present := empty.2 y m
        cases hy : latest v y ws with
        | none => simp [hy, Program.start] at present
        | some => simpa [hy] using present

#print axioms anyStart

end Sigfactory.Promises.LocalRead
