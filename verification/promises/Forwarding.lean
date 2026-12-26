import LocalRead

namespace Sigfactory.Promises.Forwarding

/-- A requirement on a value at one observation. -/
structure Requirement where
  kind : Cls → Prop
  field : Cls → Var → Prop

def Meets (r : Requirement) (v : Seen) :=
  r.kind v.cls ∧ ∀ x, r.field v.cls x → v.has x = true

/-- Which fields are known to survive and which are established on
    the way. Both guarantees concern presence at the destination. -/
structure Path where
  kept : Cls → Var → Prop
  made : Cls → Var → Prop

def Carries (path : Path) (v w : Seen) :=
  w.cls = v.cls ∧ ∀ x, path.made v.cls x ∨ (path.kept v.cls x ∧ v.has x = true) →
    w.has x = true

/-- A newly established field survives a second step only where that
    step keeps it or establishes it again. -/
def follow (first second : Path) : Path :=
  ⟨fun c x => second.kept c x ∧ first.kept c x,
   fun c x => second.made c x ∨ (second.kept c x ∧ first.made c x)⟩

theorem twoSteps (first second : Path) (v w : Seen) :
    Carries (follow first second) v w ↔
      ∃ u, Carries first v u ∧ Carries second u w := by
  constructor
  · rintro ⟨same, fields⟩
    classical
    let u : Seen := ⟨v.cls, fun x => decide
      (first.made v.cls x ∨ (first.kept v.cls x ∧ v.has x = true))⟩
    refine ⟨u, ⟨rfl, fun x h => by simpa [u] using h⟩, same, ?_⟩
    intro x h
    simp only [u, decide_eq_true_eq] at h
    apply fields
    unfold follow
    rcases h with made | ⟨kept, made | old⟩
    · exact .inl (.inl made)
    · exact .inl (.inr ⟨kept, made⟩)
    · exact .inr ⟨⟨kept, old.1⟩, old.2⟩
  · rintro ⟨u, ⟨eq, a⟩, same, b⟩
    rw [eq] at b
    refine ⟨same.trans eq, ?_⟩
    rintro x ((made | ⟨kept, made⟩) | ⟨⟨kept, old⟩, present⟩)
    · exact b x (.inl made)
    · exact b x (.inr ⟨kept, a x (.inl made)⟩)
    · exact b x (.inr ⟨kept, a x (.inr ⟨old, present⟩)⟩)

#print axioms twoSteps

/-- Nonempty paths. Intermediate observations need no type lines. -/
def chain (first : Path) : List Path → Seen → Seen → Prop
  | [], v, w => Carries first v w
  | next :: rest, v, w => ∃ u, Carries first v u ∧ chain next rest u w

theorem collapse (first : Path) (rest : List Path) (v w : Seen) :
    chain first rest v w ↔ Carries (rest.foldl follow first) v w := by
  induction rest generalizing first v with
  | nil => rfl
  | cons next rest ih =>
    rw [chain, List.foldl_cons, ← ih]
    cases rest with
    | nil => exact (twoSteps first next v w).symm
    | cons third tail =>
      simp only [chain, twoSteps]
      exact ⟨fun ⟨u, a, z, b, c⟩ => ⟨z, ⟨u, a, b⟩, c⟩,
        fun ⟨z, ⟨u, a, b⟩, c⟩ => ⟨u, a, z, b, c⟩⟩

#print axioms collapse

def Covers (path : Path) (a b : Requirement) :=
  ∀ c, a.kind c → b.kind c ∧ ∀ x, b.field c x →
    path.made c x ∨ (path.kept c x ∧ a.field c x)

/-- Exact over all observations allowed by this path. For necessity,
    choose a source with just its required fields and a destination
    with just the fields guaranteed to arrive. -/
theorem preservation (path : Path) (a b : Requirement) :
    (∀ v w, Meets a v → Carries path v w → Meets b w) ↔ Covers path a b := by
  constructor
  · intro all c kind
    classical
    let v : Seen := ⟨c, fun x => decide (a.field c x)⟩
    let w : Seen := ⟨c, fun x => decide (path.made c x ∨ (path.kept c x ∧ a.field c x))⟩
    have src : Meets a v := ⟨kind, fun x h => by simp [v, h]⟩
    have link : Carries path v w := ⟨rfl, fun x h => by simpa [v, w] using h⟩
    obtain ⟨dest, fields⟩ := all v w src link
    exact ⟨dest, fun x h => by simpa [w] using fields x h⟩
  · rintro ok v w ⟨kind, fields⟩ ⟨same, link⟩
    obtain ⟨dest, need⟩ := ok v.cls kind
    unfold Meets
    rw [same]
    refine ⟨dest, fun x hx => link x ?_⟩
    exact (need x hx).imp_right fun h => ⟨h.1, fields x h.2⟩

#print axioms preservation

def contract (p : Program) (pr : Promises) (line : Ty → Prop) : Requirement :=
  ⟨fun c => ∀ t, line t → Kind p c t, fun c x => ∃ t, line t ∧ x ∈ pr.full c⟩

theorem contractLine (p : Program) (pr : Promises) (line : Ty → Prop) (v : Seen) :
    Meets (contract p pr line) v ↔ ∀ t, line t → Has p pr v t := by
  constructor
  · rintro ⟨kind, full⟩ t h
    exact ⟨kind t h, fun x m => full x ⟨t, h, m⟩⟩
  · intro all
    refine ⟨fun t h => (all t h).1, ?_⟩
    rintro x ⟨t, h, m⟩
    exact (all t h).2 x m

#print axioms contractLine

/-- Flow uses literal class membership and has no fullness check. -/
def slot (lines : Flow.Lines) (s : Flow.Slot) : Requirement :=
  ⟨fun c => ∀ t, lines s = some t → c ∈ t, fun _ _ => False⟩

theorem arrival (lines : Flow.Lines) (place : Flow.Place) (v : Seen) :
    Meets (slot lines place.slot) v ↔ Flow.keeps lines ⟨place, v.cls⟩ := by
  simp [Meets, slot, Flow.keeps]

#print axioms arrival

/-- The target can be any of the four boundaries, including another
    argument. The path describes only the observations being compared. -/
inductive Boundary where
  | argument (site : Site) (d : Def)
  | result (d : Def)
  | store (site : Site) (c : Cls) (x : Var)
  | yieldArg (site : Site) (d : Def) (i : Nat)

variable (p : Program) (pr : Promises) (lines : Flow.Lines)

def expects : Boundary → Requirement
  | .argument _ d => contract p pr (fun t => pr.takes d = some t)
  | .result d => contract p pr (fun t => pr.gives d = some t)
  | .store _ c x => contract p pr (fun t => (c, x, t) ∈ pr.holds)
  | .yieldArg _ d i => slot lines (.yielded d i)

def checks : Boundary → Seen → Prop
  | .argument site d, v => Keeps p pr (.entered site d v)
  | .result d, v => Keeps p pr (.gave d v)
  | .store site c x, v => Keeps p pr (.stored site c x v)
  | .yieldArg site d i, v => Flow.keeps lines ⟨⟨site, .yielded d i⟩, v.cls⟩

theorem boundary (b : Boundary) (v : Seen) :
    checks p pr lines b v ↔ Meets (expects p pr lines b) v := by
  cases b with
  | yieldArg site d i => exact (arrival lines ⟨site, .yielded d i⟩ v).symm
  | _ => simp only [checks, expects, Keeps, contractLine]

#print axioms boundary

/-- Several checks of the same observation can jointly imply a line
    which none implies alone. -/
def joint (bs : List Boundary) : Requirement :=
  ⟨fun c => ∀ b ∈ bs, (expects p pr lines b).kind c,
   fun c x => ∃ b ∈ bs, (expects p pr lines b).field c x⟩

theorem together (bs : List Boundary) (v : Seen) :
    (∀ b ∈ bs, checks p pr lines b v) ↔ Meets (joint p pr lines bs) v := by
  simp only [boundary]
  constructor
  · intro all
    refine ⟨fun b m => (all b m).1, ?_⟩
    rintro x ⟨b, m, req⟩
    exact (all b m).2 x req
  · rintro ⟨kind, fields⟩ b m
    exact ⟨kind b m, fun x h => fields x ⟨b, m, h⟩⟩

#print axioms together

theorem between (bs : List Boundary) (b : Boundary) (path : Path) :
    (∀ v w, (∀ a ∈ bs, checks p pr lines a v) → Carries path v w → checks p pr lines b w) ↔
    Covers path (joint p pr lines bs) (expects p pr lines b) := by
  simp only [together]
  simp only [boundary, preservation]

#print axioms between

/-- A read is subject to every line for that field. A line still
    applies after a deletion, when the observed value is nil. -/
theorem fromRead (s : State) (ws : List LocalRead.Update) (o : Obj) (x : Var)
    (target : Boundary) (path : Path) (w : Seen)
    (localChecks : ∀ ty, (o.cls, x, ty) ∈ pr.holds → LocalRead.needed p pr s ws o x ty)
    (link : Carries path (LocalRead.observe p (LocalRead.finish s ws) o x) w)
    (cover : Covers path (contract p pr (fun ty => (o.cls, x, ty) ∈ pr.holds))
      (expects p pr lines target)) :
    checks p pr lines target w := by
  apply (boundary p pr lines target w).mpr
  apply (preservation _ _ _).mpr cover _ _ _ link
  apply (contractLine _ _ _ _).mpr
  exact fun ty m => (LocalRead.exactRead _ _ _ _ _ _ _).mpr (localChecks ty m)

#print axioms fromRead

namespace Example

def program := Page.program .self
def promises : Promises := { Page.written with
  takes := fun _ => some [2, 3]
  gives := fun _ => some [2, 4]
  holds := [(0, 0, [2])] }
def yields : Flow.Lines := fun s => if s = .yielded 0 0 then some [2] else none
def lose : Path := ⟨fun _ _ => False, fun _ _ => False⟩

open Boundary

/-- Neither the argument nor the result alone suffices. Together
    they cover both the store and the yield, even without stability
    of any field. Only observations with the stated links count. -/
theorem intersection :
    let src := [argument 0 0, result 0]
    let ok := checks program promises yields
    (∀ v w, (∀ a ∈ src, ok a v) → Carries lose v w →
      ok (store 1 0 0) w ∧ ok (yieldArg 2 0 0) w) ∧
    (∃ v, ok (argument 0 0) v ∧ ¬ ok (store 1 0 0) v) ∧
    (∃ v, ok (result 0) v ∧ ¬ ok (yieldArg 2 0 0) v) := by
  intro src ok
  have covers (b : Boundary) (h : b = store 1 0 0 ∨ b = yieldArg 2 0 0) :
      Covers lose (joint program promises yields src) (expects program promises yields b) := by
    intro c hc
    simp [src, joint, expects, contract, promises, Kind, program, Page.program, Page.vip, Page.page] at hc
    rcases h with rfl | rfl <;>
      simp [expects, contract, promises, Kind, program, Page.program, Page.vip, Page.page,
        Page.written, slot, yields] <;> grind
  refine ⟨fun v w hv path => ⟨(between _ _ _ src _ lose).mpr (covers _ (.inl rfl)) v w hv path,
    (between _ _ _ src _ lose).mpr (covers _ (.inr rfl)) v w hv path⟩,
    ⟨Shop.plain 3, ?_⟩, ⟨Shop.plain 4, ?_⟩⟩
  all_goals simp [ok, checks, Keeps, promises, Has, Full, Kind, program, Page.program,
    Shop.plain, Page.written, Flow.keeps, yields, Page.vip, Page.page]

#print axioms intersection

end Example
end Sigfactory.Promises.Forwarding
