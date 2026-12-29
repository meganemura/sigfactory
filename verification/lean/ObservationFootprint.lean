import CoreRuby

/-! A bound for a Core Ruby expression is about each observed state. It cannot
certify an argument or a transient mutation by comparing the endpoints of a call.
See the route inventory in docs/observation-footprints.md. -/
namespace Sigfactory.CoreRuby.Observation

inductive Slot where
  | klass (id : ObjId)
  | field (id : ObjId) (name : IvarName)
  | method (owner : ClassId) (name : MethodName)
  | singleton (owner : ClassId) (name : MethodName)
  | ancestry (owner : ClassId)
  | const (name : ClassId)
  deriving DecidableEq

inductive Cell where
  | className (c : Option ClassId)
  | value (v : Option Val)
  | body (b : Option Expr)
  | parents (cs : List ClassId)

def Slot.read (s : State) : Slot → Cell
  | .klass i => .className ((s.heap i).map Obj.klass)
  | .field i x => .value ((s.heap i).map (fun o => o.ivars x))
  | .method c m => .body (s.methods c m)
  | .singleton c m => .body (s.singletonMethods c m)
  | .ancestry c => .parents (s.ancestors c)
  | .const c => .className (s.consts c)

abbrev Region := Slot → Prop
abbrev Reads := Slot → Slot → Prop

inductive Lost (F : Region) (reads : Reads) : Slot → Prop where
  | hit {x} : F x → Lost F reads x
  | via {x y} : reads x y → Lost F reads y → Lost F reads x

variable {F G : Region} {reads : Reads} {x : Slot}

theorem lost_least (seed : ∀ k, F k → G k)
    (step : ∀ a b, reads a b → G b → G a) (lost : Lost F reads x) : G x := by
  induction lost with
  | hit h => exact seed _ h
  | via h _ ih => exact step _ _ h ih

theorem Lost.mono (sub : ∀ k, F k → G k) (h : Lost F reads x) : Lost G reads x :=
  lost_least (fun k hk => .hit (sub k hk)) (fun _ _ r l => .via r l) h

variable {lib : LibStep} {p : Program} {self : ObjId} {e : Expr}

/-- For a single evaluation boundary. A client observing a nested evaluation
needs a bound there too. -/
def Bounded (lib : LibStep) (p : Program) (self : ObjId) (e : Expr) (F : Region) :=
  ∀ {s t out}, Eval lib p self e s t out → ∀ k, ¬ F k → Slot.read t k = Slot.read s k

theorem Bounded.inter (a : Bounded lib p self e F) (b : Bounded lib p self e G) :
    Bounded lib p self e (fun k => F k ∧ G k) := by
  intro s t out run k keep
  by_cases h : F k
  · exact b run k (fun g => keep ⟨h, g⟩)
  · exact a run k h

/-- Only direct, effect-free operands are recognized here. In particular a
write with a computed right hand side can have arbitrary additional effects. -/
def footprint (self : ObjId) : Expr → Region
  | .lit _ | .ivarRead _ => fun _ => False
  | .ivarWrite x (.lit _) => fun k => k = .field self x
  | .mixin c _ => fun k => k = .ancestry c
  | .singletonDef c m _ => fun k => k = .singleton c m
  | .constAlias c _ => fun k => k = .const c
  | .aliasMethod c m _ => fun k => k = .method c m
  | _ => fun _ => True

private theorem write_frame (s : State) (i : ObjId) (x : IvarName) (v : Val)
    (k : Slot) (h : k ≠ .field i x) :
    Slot.read (s.writeIvar i x v) k = Slot.read s k := by
  cases k <;> simp [Slot.read, State.writeIvar]
  · split
    · subst_vars; split <;> simp_all
    · rfl
  · split
    · subst_vars
      simp at h
      split <;> simp_all
    · rfl

theorem footprint_bounded : Bounded lib p self e (footprint self e) := by
  intro s t out run k h
  cases run <;> try exact (h trivial).elim
  case lit | ivarRead => rfl
  case ivarWrite _ rhs _ _ rhsRun =>
    cases rhs <;> try exact (h trivial).elim
    cases rhsRun
    exact write_frame _ _ _ _ k h
  all_goals
    cases k <;> simp_all [Slot.read, footprint, State.addAncestor, State.defineSingleton,
      State.writeConst, State.copyMethod]

/-- A fact can depend on more than its own slot. Its producer proves stability
under agreement on those reads. -/
def Checked (reads : Reads) (claim : Slot → State → Prop) :=
  ∀ k s t, claim k s → Slot.read t k = Slot.read s k →
    (∀ j, reads k j → Slot.read t j = Slot.read s j) → claim k t

theorem kept_sound {claim : Slot → State → Prop} (checked : Checked reads claim)
    (bound : Bounded lib p self e F) {s t out} (run : Eval lib p self e s t out)
    (keep : ¬ Lost F reads x) (ok : claim x s) : claim x t :=
  checked x s t ok (bound run x (fun h => keep (.hit h)))
    (fun j r => bound run j (fun h => keep (.via r (.hit h))))

/-- A trace of observation boundaries. No equality of the two endpoints can
mask a write at an intermediate boundary. -/
inductive Trace (lib : LibStep) (p : Program) (F : Region) : State → State → Prop where
  | start {s} : Trace lib p F s s
  | step {s t u i a result} : Trace lib p F s t → Eval lib p i a t u result →
      (∀ k, footprint i a k → F k) → Trace lib p F s u

theorem kept_at_every_prefix {claim : Slot → State → Prop} (checked : Checked reads claim)
    {s t} (runs : Trace lib p F s t) (keep : ¬ Lost F reads x) (ok : claim x s) :
    claim x t := by
  induction runs with
  | start => exact ok
  | step _ run sub ih =>
    exact kept_sound checked footprint_bounded run (fun l => keep (l.mono sub)) ih

def fieldType (ty : Ty) (k : Slot) (s : State) : Prop :=
  ∃ v, Slot.read s k = .value (some v) ∧ v.hasTy ty

theorem field_checked (ty : Ty) (deps : Reads) : Checked deps (fieldType ty) := by
  intro k s t ok same _
  unfold fieldType
  rw [same]
  exact ok

theorem typed_read {i name s t v ty}
    (typed : fieldType ty (.field i name) s)
    (run : Eval lib p i (.ivarRead name) s t (.val v)) : v.hasTy ty := by
  cases run with
  | ivarRead found =>
    obtain ⟨w, eq, hw⟩ := typed
    simp [Slot.read, found] at eq
    exact eq.symm ▸ hw

private def shop : State where
  heap := fun _ => some ⟨"Cart", fun _ => .int 1⟩
  methods := fun _ _ => none
  singletonMethods := fun _ _ => none
  ancestors := fun _ => []
  consts := fun _ => none

/-- Two objects have the same class and field name. The first receives a
string. The second still returns an integer. Both evaluations really exist. -/
example (lib : LibStep) (p : Program) :
    ∃ t v, Eval lib p 0 (.ivarWrite "price" (.lit .str)) shop t (.val (.str "s")) ∧
      Eval lib p 1 (.ivarRead "price") t t (.val v) ∧ v.hasTy .int := by
  let t := shop.writeIvar 0 "price" (.str "s")
  have write : Eval lib p 0 (.ivarWrite "price" (.lit .str)) shop t (.val (.str "s")) :=
    .ivarWrite (.lit trivial)
  have read : Eval lib p 1 (.ivarRead "price") t t (.val (.int 1)) :=
    .ivarRead (o := ⟨"Cart", fun _ => .int 1⟩) rfl
  have keep : ¬ Lost (footprint 0 (.ivarWrite "price" (.lit .str)))
      (fun _ _ => False) (.field 1 "price") := by
    intro l
    cases l with
    | hit h => cases h
    | via h _ => contradiction
  have initial : fieldType .int (.field 1 "price") shop := ⟨.int 1, rfl, trivial⟩
  exact ⟨t, _, write, read, typed_read
    (kept_sound (field_checked _ _) footprint_bounded write keep initial) read⟩

end Sigfactory.CoreRuby.Observation
