/-
  A type written as a promise, and the places where it can leak.

  `def notify(user)` with `(User) -> void` written by a person or an agent
  is a promise: nothing but a User arrives there. This file says what a
  program can do (`Run`), lists from the text alone the places where a
  promise can break (`leaks`), and proves that the first promise a run
  breaks breaks at a listed place (`first_break_is_listed`). `Run` knows
  neither the promises nor the list, so the list being complete is what is
  proved here and not what is assumed.

  Boundary: one parameter and locals written once, results, calls by a name
  that the text shows or computes, and code that nobody read. No instance
  variables and no blocks: a read of one is an `outer` value with no type.
  That a Ruby text is the `Program` here, with the methods that answer each
  name, is trusted; README.md lists it.
-/

namespace Sigfactory.Promises

abbrev Cls := Nat
abbrev Name := Nat
abbrev Def := Nat
abbrev Site := Nat

/-- A union of classes. A value is known here by its class alone. -/
abbrev Ty := List Cls

/-- Whom a check asks. `value.is_a?(User)` asks the value, whose class may
    have an `is_a?` of its own. `User === value` asks the class, which is an
    object of a class `c` that it has to itself. -/
inductive Asked where
  | value (n : Name)
  | object (c : Cls) (n : Name)
  deriving Repr

inductive Expr where
  /-- A literal, nil, or the bare object that `new` makes. `User.new(x)`
      is this, then a `call` of `initialize` with x, then the object. -/
  | made (c : Cls)
  /-- The parameter (the last local of a body) or a local. -/
  | var (i : Nat)
  | self
  /-- A value from code that is not here, with the type a signature gives
      it: `User.find(id)`, or with none, `JSON.parse(text)`. -/
  | outer (site : Site) (type : Option Ty)
  | seq (first next : Expr)
  /-- `x = value; next` -/
  | bind (value next : Expr)
  | branch (test yes no : Expr)
  /-- `raise unless value.is_a?(User)`, or `raise unless User === value`, and
      then the value. -/
  | check (site : Site) (asked : Asked) (type : Ty) (value : Expr)
  /-- `receiver.name(arg)`. `names` holds the names a `send` can take, or is
      none where the text does not show them. -/
  | call (site : Site) (receiver : Expr) (names : Option (List Name)) (arg : Expr)
  /-- Code that nobody read, as a gem that is given a method's name: it may
      call anything with anything, and may define methods. It does not
      write a local of the code around it. An `eval` can, so there each read
      of a local has to be an `outer` value with no type. -/
  | unread (site : Site)
  deriving Repr

structure Program where
  /-- The body of each def. One that is in `answers` alone has no text
      (`Program.body`). -/
  bodies : List Expr
  main : Expr
  /-- `(c, n, d)`: an object of class `c` answers `n` with the def `d`. -/
  answers : List (Cls × Name × Def)
  /-- `(c, b)`: `b` is above `c`. -/
  above : List (Cls × Cls)

/-- What a def runs. One with no text here, as a method written in C, is
    code that nobody read, at place 0. -/
def Program.body (p : Program) (d : Def) : Expr := p.bodies[d]?.getD (.unread 0)

/-- What is written by hand. A place with no line is not promised. -/
structure Promises where
  takes : Def → Option Ty
  gives : Def → Option Ty
  /-- Whether the signature at the place of an `outer` value is taken. -/
  trusts : Site → Bool

/-! ### What a run does -/

/-- Which def answers a name now. Code that nobody read can change it. -/
abbrev World := Cls → Name → Def → Prop

def Program.world (p : Program) : World := fun c n d => (c, n, d) ∈ p.answers

/-- What a run did, in order. -/
inductive Event where
  | entered (site : Site) (d : Def) (v : Cls)
  | gave (d : Def) (v : Cls)
  | came (site : Site) (type : Ty) (v : Cls)
  | passed (site : Site) (type : Ty) (v : Cls)
  | changed (site : Site) (w : World)

structure Frame where
  self : Cls
  locals : List Cls

def allowed : Option (List Name) → Name → Prop
  | none, _ => True
  | some ns, n => n ∈ ns

/-- The class of the object that a check on `v` asks. -/
def Asked.who (v : Cls) : Asked → Cls
  | .value _ => v
  | .object c _ => c

def Asked.name : Asked → Name
  | .value n | .object _ n => n

def came (site : Site) (v : Cls) : Option Ty → List Event
  | none => []
  | some t => [.came site t v]

def gave (d : Def) : Option Cls → List Event
  | none => []
  | some v => [.gave d v]

/-- The runs of an expression, with what each did. The end is none where the
    run raised, or where we stop looking: `cut` may end any run anywhere, so a
    run that never ends is here with each of its beginnings. -/
inductive Run (p : Program) : World → Frame → Expr → List Event → World → Option Cls → Prop where
  | cut {w f e} : Run p w f e [] w none
  | made {w f c} : Run p w f (.made c) [] w (some c)
  | var {w f i v} : f.locals[i]? = some v → Run p w f (.var i) [] w (some v)
  | self {w f} : Run p w f .self [] w (some f.self)
  | outer {w f site type v} : Run p w f (.outer site type) (came site v type) w (some v)
  | seqStop {w f a b t w'} : Run p w f a t w' none → Run p w f (.seq a b) t w' none
  | seq {w f a b t w' v t' w'' out} :
      Run p w f a t w' (some v) → Run p w' f b t' w'' out → Run p w f (.seq a b) (t ++ t') w'' out
  | bindStop {w f a b t w'} : Run p w f a t w' none → Run p w f (.bind a b) t w' none
  | bind {w f a b t w' v t' w'' out} :
      Run p w f a t w' (some v) → Run p w' ⟨f.self, v :: f.locals⟩ b t' w'' out →
      Run p w f (.bind a b) (t ++ t') w'' out
  | branchStop {w f c a b t w'} : Run p w f c t w' none → Run p w f (.branch c a b) t w' none
  | yes {w f c a b t w' v t' w'' out} :
      Run p w f c t w' (some v) → Run p w' f a t' w'' out → Run p w f (.branch c a b) (t ++ t') w'' out
  | no {w f c a b t w' v t' w'' out} :
      Run p w f c t w' (some v) → Run p w' f b t' w'' out → Run p w f (.branch c a b) (t ++ t') w'' out
  | checkStop {w f site asked type a t w' out} :
      Run p w f a t w' out → Run p w f (.check site asked type a) t w' none
  /-- Ruby's own method answers, by the class of the value. -/
  | check {w f site asked type a t w' v} :
      Run p w f a t w' (some v) → (∀ d, ¬ w' (asked.who v) asked.name d) →
      (∃ c ∈ type, v = c ∨ (v, c) ∈ p.above) →
      Run p w f (.check site asked type a) t w' (some v)
  /-- A def answers in its place. It is given some object `u`, does what its
      body does, and may say yes of any value. -/
  | checkOwn {w f site asked type a t w' v u d body t' w'' x} :
      Run p w f a t w' (some v) → w' (asked.who v) asked.name d → p.body d = body →
      Run p w' ⟨asked.who v, [u]⟩ body t' w'' (some x) →
      Run p w f (.check site asked type a)
        (t ++ (.entered site d u :: (t' ++ gave d (some x)) ++ [.passed site type v])) w'' (some v)
  /-- The def that answers said no, raised, or never came back. -/
  | checkOwnStop {w f site asked type a t w' v u d body t' w'' out} :
      Run p w f a t w' (some v) → w' (asked.who v) asked.name d → p.body d = body →
      Run p w' ⟨asked.who v, [u]⟩ body t' w'' out →
      Run p w f (.check site asked type a) (t ++ (.entered site d u :: (t' ++ gave d out))) w'' none
  | receiverStop {w f site r ns a t w'} : Run p w f r t w' none → Run p w f (.call site r ns a) t w' none
  | argStop {w f site r ns a t w' s t' w''} :
      Run p w f r t w' (some s) → Run p w' f a t' w'' none → Run p w f (.call site r ns a) (t ++ t') w'' none
  /-- The call runs a def of the program. -/
  | call {w f site r ns a t w' s t' w'' v n d body t'' w''' out} :
      Run p w f r t w' (some s) → Run p w' f a t' w'' (some v) →
      allowed ns n → w'' s n d → p.body d = body →
      Run p w'' ⟨s, [v]⟩ body t'' w''' out →
      Run p w f (.call site r ns a) (t ++ (t' ++ (.entered site d v :: (t'' ++ gave d out)))) w''' out
  /-- The call runs a method that is not of the program. What such a method
      does to the program is an `unread` of its own. -/
  | elsewhere {w f site r ns a t w' s t' w'' v n u} :
      Run p w f r t w' (some s) → Run p w' f a t' w'' (some v) →
      allowed ns n → (∀ d, ¬ w'' s n d) →
      Run p w f (.call site r ns a) (t ++ t') w'' (some u)
  | unread {w f site u} : Run p w f (.unread site) [] w (some u)
  | unreadCall {w f site s v n d body t w' out t' w'' out'} :
      w s n d → p.body d = body → Run p w ⟨s, [v]⟩ body t w' out →
      Run p w' f (.unread site) t' w'' out' →
      Run p w f (.unread site) (.entered site d v :: (t ++ gave d out) ++ t') w'' out'
  | unreadChange {w f site w' t w'' out} :
      Run p w' f (.unread site) t w'' out → Run p w f (.unread site) (.changed site w' :: t) w'' out

/-! ### When an event keeps the promises -/

def Has (p : Program) (v : Cls) (t : Ty) : Prop := ∃ c ∈ t, v = c ∨ (v, c) ∈ p.above

/-- An event keeps the promises: the value is one that the line promises, a
    value of a library is what its signature says, what passed a check is what
    the check says, and no name got another def. -/
def Keeps (p : Program) (pr : Promises) : Event → Prop
  | .entered _ d v => ∀ t, pr.takes d = some t → Has p v t
  | .gave d v => ∀ t, pr.gives d = some t → Has p v t
  | .came site t v => pr.trusts site = true → Has p v t
  | .passed _ t v => Has p v t
  | .changed _ w => ∀ c n d, w c n d ↔ p.world c n d

/-! ### The list, from the text alone -/

/-- A place where a promise can break, named so that a person can go there. -/
inductive Leak where
  /-- This place may hand the def another value. -/
  | arg (site : Site) (d : Def)
  /-- The body of the def may give another value. -/
  | result (d : Def)
  /-- A library's signature is taken at its word here. -/
  | signature (site : Site)
  /-- The check here may be answered by a method that is not Ruby's own. -/
  | question (site : Site)
  /-- Unread code here may define methods. -/
  | defines (site : Site)
  deriving DecidableEq, Repr

def Event.place : Event → Leak
  | .entered site d _ => .arg site d
  | .gave d _ => .result d
  | .came site _ _ => .signature site
  | .passed site _ _ => .question site
  | .changed site _ => .defines site

def under (p : Program) (c b : Cls) : Bool := c == b || p.above.contains (c, b)

/-- Every value of the first type is one of the second. -/
def fits (p : Program) (a b : Ty) : Bool := a.all fun c => b.any fun d => under p c d

/-- The classes a value of the type can have. -/
def classes (p : Program) (t : Ty) : List Cls :=
  t ++ (p.above.filter fun e => t.contains e.2).map (·.1)

/-- The defs a call may run. With no type for the receiver, each that has
    the name. -/
def targets (p : Program) (receiver : Option Ty) (ns : Option (List Name)) : List Def :=
  (p.answers.filter fun row =>
    (match receiver with | none => true | some t => (classes p t).contains row.1) &&
    (match ns with | none => true | some ns => ns.contains row.2.1)).map (·.2.2)

/-- The defs that may answer a check in place of Ruby's own method. -/
def answering (p : Program) (value : Option Ty) : Asked → List Def
  | .value n => targets p value (some [n])
  | .object c n => targets p (some [c]) (some [n])

/-- Each type of a list joined, none where one is not known. -/
def join : List (Option Ty) → Option Ty
  | [] => some []
  | none :: _ => none
  | some t :: rest => (join rest).map (t ++ ·)

/-- What a call gives: known where the class of the receiver and the name
    are, each such class answers, and each def that answers has a line. -/
def callType (p : Program) (pr : Promises) (receiver : Option Ty) (ns : Option (List Name)) : Option Ty :=
  match receiver, ns with
  | some t, some ns =>
    if (classes p t).all fun c => ns.all fun n => p.answers.any fun row => row.1 == c && row.2.1 == n then
      join ((targets p (some t) (some ns)).map pr.gives)
    else none
  | _, _ => none

/-- The text around an expression: the def it is in and the types of its
    locals. -/
structure Scope where
  self : Option Ty
  locals : List (Option Ty)

def typeOf (p : Program) (pr : Promises) : Scope → Expr → Option Ty
  | _, .made c => some [c]
  | g, .var i => (g.locals[i]?).join
  | g, .self => g.self
  | _, .outer site t => if pr.trusts site then t else none
  | g, .seq _ b => typeOf p pr g b
  | g, .bind a b => typeOf p pr ⟨g.self, typeOf p pr g a :: g.locals⟩ b
  | g, .branch _ a b => join [typeOf p pr g a, typeOf p pr g b]
  | _, .check _ _ t _ => some t
  | g, .call _ r ns _ => callType p pr (typeOf p pr g r) ns
  | _, .unread _ => none

/-- Whether a value of what is known fits what is promised. -/
def agrees (p : Program) (known promised : Option Ty) : Bool :=
  match promised, known with
  | none, _ => true
  | some _, none => false
  | some t, some k => fits p k t

def leaksIn (p : Program) (pr : Promises) : Scope → Expr → List Leak
  | _, .made _ | _, .var _ | _, .self => []
  | _, .outer _ none => []
  | _, .outer site (some _) => if pr.trusts site then [.signature site] else []
  | g, .seq a b => leaksIn p pr g a ++ leaksIn p pr g b
  | g, .bind a b => leaksIn p pr g a ++ leaksIn p pr ⟨g.self, typeOf p pr g a :: g.locals⟩ b
  | g, .branch c a b => leaksIn p pr g c ++ (leaksIn p pr g a ++ leaksIn p pr g b)
  | g, .check site asked _ a =>
    let own := answering p (typeOf p pr g a) asked
    leaksIn p pr g a ++ ((own.filter fun d => (pr.takes d).isSome).map (.arg site) ++
      if own.isEmpty then [] else [.question site])
  | g, .call site r ns a =>
    leaksIn p pr g r ++ (leaksIn p pr g a ++
      ((targets p (typeOf p pr g r) ns).filter fun d => !agrees p (typeOf p pr g a) (pr.takes d)).map (.arg site))
  | _, .unread site =>
    .defines site :: ((p.answers.map (·.2.2)).filter fun d => (pr.takes d).isSome).map (.arg site)

/-- The scope of a def: self is of a class that answers with it. -/
def scopeOf (p : Program) (pr : Promises) (d : Def) : Scope :=
  ⟨some ((p.answers.filter fun row => row.2.2 == d).map (·.1)), [pr.takes d]⟩

def leaksOf (p : Program) (pr : Promises) (d : Def) (body : Expr) : List Leak :=
  leaksIn p pr (scopeOf p pr d) body ++
    if agrees p (typeOf p pr (scopeOf p pr d) body) (pr.gives d) then [] else [.result d]

/-- **The list.** -/
def leaks (p : Program) (pr : Promises) : List Leak :=
  leaksIn p pr ⟨none, []⟩ p.main ++
    (p.answers.map (·.2.2)).eraseDups.flatMap fun d => leaksOf p pr d (p.body d)

/-- The table of classes holds what is above what is above. -/
def ordered (p : Program) : Bool :=
  p.above.all fun a => p.above.all fun b => a.2 != b.1 || p.above.contains (a.1, b.2)

/-! ### The proof -/

variable {p : Program} {pr : Promises}

/-- The first event that breaks a promise, if there is one, is at a place of
    the list. -/
def Blamed (p : Program) (pr : Promises) (list : List Leak) : List Event → Prop
  | [] => True
  | e :: rest => (Keeps p pr e ∧ Blamed p pr list rest) ∨ (¬ Keeps p pr e ∧ e.place ∈ list)

def AllKeep (p : Program) (pr : Promises) (t : List Event) : Prop := ∀ e ∈ t, Keeps p pr e

theorem blamed_append {list a b} (ha : Blamed p pr list a) (hb : AllKeep p pr a → Blamed p pr list b) :
    Blamed p pr list (a ++ b) := by
  induction a with
  | nil => exact hb (by intro e m; cases m)
  | cons e rest ih =>
    rcases ha with ⟨k, r⟩ | bad
    · refine .inl ⟨k, ih r fun all => hb ?_⟩
      intro e' m
      cases m with
      | head => exact k
      | tail _ m => exact all e' m
    · exact .inr bad

theorem blamed_one {list e} (h : ¬ Keeps p pr e → e.place ∈ list) : Blamed p pr list [e] := by
  by_cases k : Keeps p pr e
  · exact .inl ⟨k, trivial⟩
  · exact .inr ⟨k, h k⟩

theorem allKeep_append {a b} : AllKeep p pr (a ++ b) ↔ AllKeep p pr a ∧ AllKeep p pr b := by
  simp only [AllKeep, List.mem_append]
  exact ⟨fun h => ⟨fun e m => h e (.inl m), fun e m => h e (.inr m)⟩, fun h e m => m.elim (h.1 e) (h.2 e)⟩

/-- A value agrees with what is known of it. -/
def Fine (p : Program) (v : Cls) (k : Option Ty) : Prop := ∀ t, k = some t → Has p v t

theorem has_fits (ord : ordered p = true) {v a b} (h : Has p v a) (f : fits p a b = true) : Has p v b := by
  obtain ⟨c, mc, hc⟩ := h
  simp only [fits, List.all_eq_true, List.any_eq_true, under, Bool.or_eq_true, beq_iff_eq,
    List.contains_iff_mem] at f
  obtain ⟨d, md, hd⟩ := f c mc
  refine ⟨d, md, ?_⟩
  rcases hc with rfl | hc
  · exact hd
  · rcases hd with rfl | hd
    · exact .inr hc
    · simp only [ordered, List.all_eq_true] at ord
      have := ord _ hc _ hd
      simp at this
      exact .inr this

theorem fine_agrees (ord : ordered p = true) {v k q} (h : Fine p v k) (a : agrees p k q = true) : Fine p v q := by
  intro t eq
  subst eq
  cases k with
  | none => simp [agrees] at a
  | some k => exact has_fits ord (h k rfl) a

theorem has_classes {v t} (h : Has p v t) : v ∈ classes p t := by
  obtain ⟨c, mc, hc⟩ := h
  simp only [classes, List.mem_append, List.mem_map, List.mem_filter, List.contains_iff_mem]
  rcases hc with rfl | hc
  · exact .inl mc
  · exact .inr ⟨(v, c), ⟨hc, mc⟩, rfl⟩

theorem mem_targets {s n d r ns} (row : (s, n, d) ∈ p.answers) (hr : Fine p s r) (hn : allowed ns n) :
    d ∈ targets p r ns := by
  simp only [targets, List.mem_map, List.mem_filter, Bool.and_eq_true]
  refine ⟨(s, n, d), ⟨row, ?_, ?_⟩, rfl⟩
  · cases r with
    | none => rfl
    | some t => simpa using has_classes (hr t rfl)
  · cases ns with
    | none => rfl
    | some ns => simpa [allowed] using hn

theorem join_has {l : List (Option Ty)} {t} (h : join l = some t) {k} (m : k ∈ l) :
    ∃ u, k = some u ∧ ∀ v, Has p v u → Has p v t := by
  induction l generalizing t with
  | nil => cases m
  | cons a rest ih =>
    cases a with
    | none => simp [join] at h
    | some a =>
      simp only [join, Option.map_eq_some_iff] at h
      obtain ⟨u, hu, rfl⟩ := h
      cases m with
      | head => exact ⟨a, rfl, fun v ⟨c, mc, hc⟩ => ⟨c, List.mem_append_left _ mc, hc⟩⟩
      | tail _ m =>
        obtain ⟨x, hx, sub⟩ := ih hu m
        exact ⟨x, hx, fun v hv => by
          obtain ⟨c, mc, hc⟩ := sub v hv
          exact ⟨c, List.mem_append_right _ mc, hc⟩⟩

theorem fine_join {l : List (Option Ty)} {k v} (m : k ∈ l) (h : Fine p v k) : Fine p v (join l) := by
  intro t eq
  obtain ⟨u, hu, sub⟩ := join_has (p := p) eq m
  exact sub v (h u hu)

/-- The world of a run whose events all keep is the one of the text. -/
def Same (p : Program) (w : World) : Prop := ∀ c n d, w c n d ↔ p.world c n d

/-- The locals and self of a frame agree with the scope. -/
def Fits (p : Program) (f : Frame) (g : Scope) : Prop :=
  Fine p f.self g.self ∧ ∀ (i : Nat) (v : Cls), f.locals[i]? = some v → Fine p v (g.locals[i]?).join

theorem fits_bind {f : Frame} {g : Scope} {v k} (h : Fits p f g) (hv : Fine p v k) :
    Fits p ⟨f.self, v :: f.locals⟩ ⟨g.self, k :: g.locals⟩ := by
  refine ⟨h.1, ?_⟩
  intro i u hu
  cases i with
  | zero => simp at hu; subst hu; simpa using hv
  | succ i => simpa using h.2 i u (by simpa using hu)

theorem fits_entry {s n d v} (row : (s, n, d) ∈ p.answers) (hv : Fine p v (pr.takes d)) :
    Fits p ⟨s, [v]⟩ (scopeOf p pr d) := by
  refine ⟨?_, ?_⟩
  · intro t eq
    simp only [scopeOf, Option.some.injEq] at eq
    subst eq
    exact ⟨s, by simpa using ⟨n, row⟩, .inl rfl⟩
  · intro i u hu
    cases i with
    | zero => simp at hu; subst hu; simpa [scopeOf] using hv
    | succ i => simp at hu

theorem leaksOf_sub {s n d body} (row : (s, n, d) ∈ p.answers) (h : p.body d = body) :
    ∀ l ∈ leaksOf p pr d body, l ∈ leaks p pr := by
  intro l m
  subst h
  exact List.mem_append_right _ (List.mem_flatMap.mpr
    ⟨d, List.mem_eraseDups.mpr (List.mem_map.mpr ⟨_, row, rfl⟩), m⟩)

/-- What the induction carries: blame goes to the list, and while every
    promise is kept, what is known of the value and of the world is true. -/
def Good (p : Program) (pr : Promises) (t : List Event) (w : World) (out : Option Cls) (k : Option Ty) : Prop :=
  Blamed p pr (leaks p pr) t ∧ (AllKeep p pr t → Same p w ∧ ∀ v, out = some v → Fine p v k)

theorem good_seq {t w v k t' w' out k'} (h : Good p pr t w (some v) k)
    (next : Same p w → Fine p v k → Good p pr t' w' out k') : Good p pr (t ++ t') w' out k' := by
  refine ⟨blamed_append h.1 fun all => ?_, fun all => ?_⟩
  · have := h.2 all; exact (next this.1 (this.2 v rfl)).1
  · have ⟨a, b⟩ := allKeep_append.mp all
    have := h.2 a; exact (next this.1 (this.2 v rfl)).2 b

theorem good_stop {t w out k k'} (h : Good p pr t w out k) : Good p pr t w none k' :=
  ⟨h.1, fun all => ⟨(h.2 all).1, by intro v eq; cases eq⟩⟩

/-- A body that was entered, with the value it gives back. -/
theorem good_body {site s n d body v t w out} (row : (s, n, d) ∈ p.answers) (here : p.body d = body)
    (ord : ordered p = true)
    (arg : ¬ Fine p v (pr.takes d) → Leak.arg site d ∈ leaks p pr)
    (inside : Fine p v (pr.takes d) →
      Good p pr t w out (typeOf p pr (scopeOf p pr d) body)) :
    Good p pr (.entered site d v :: (t ++ gave d out)) w out (pr.gives d) := by
  have res : agrees p (typeOf p pr (scopeOf p pr d) body) (pr.gives d) = false → Leak.result d ∈ leaks p pr := by
    intro no
    refine leaksOf_sub row here _ ?_
    simp [leaksOf, no]
  by_cases fine : Fine p v (pr.takes d)
  · have g := inside fine
    have last : AllKeep p pr t → Blamed p pr (leaks p pr) (gave d out) := by
      intro all
      cases out with
      | none => trivial
      | some u =>
        refine blamed_one fun bad => res ?_
        cases eq : agrees p (typeOf p pr (scopeOf p pr d) body) (pr.gives d) with
        | false => rfl
        | true => exact absurd (fine_agrees ord ((g.2 all).2 u rfl) eq) bad
    refine ⟨.inl ⟨fine, blamed_append g.1 last⟩, fun all => ?_⟩
    have rest : AllKeep p pr (t ++ gave d out) := fun e m => all e (List.mem_cons_of_mem _ m)
    have ⟨a, b⟩ := allKeep_append.mp rest
    refine ⟨(g.2 a).1, ?_⟩
    intro u eq
    subst eq
    exact b (.gave d u) (List.mem_singleton_self _)
  · exact ⟨.inr ⟨fine, arg fine⟩, fun all => absurd (all _ (List.mem_cons_self ..)) fine⟩

theorem mem_answering {v d k} {asked : Asked} (row : (asked.who v, asked.name, d) ∈ p.answers) (hv : Fine p v k) :
    d ∈ answering p k asked := by
  cases asked with
  | value n => exact mem_targets row hv (show allowed (some [n]) n from List.mem_singleton_self _)
  | object c n =>
    exact mem_targets (r := some [c]) row (fun t eq => by cases eq; exact ⟨c, List.mem_singleton_self _, .inl rfl⟩)
      (show allowed (some [n]) n from List.mem_singleton_self _)

/-- The body of a def that answers a check, whatever object it is given. -/
theorem asked_body {site s n d body u t w out} (ord : ordered p = true) (row : (s, n, d) ∈ p.answers)
    (here : p.body d = body) (listed : (pr.takes d).isSome → Leak.arg site d ∈ leaks p pr)
    (inside : Fine p u (pr.takes d) → Good p pr t w out (typeOf p pr (scopeOf p pr d) body)) :
    Good p pr (.entered site d u :: (t ++ gave d out)) w out (pr.gives d) :=
  good_body row here ord (fun bad => listed (by
    cases eq : pr.takes d with
    | none => exact absurd (by intro t ht; rw [eq] at ht; cases ht) bad
    | some _ => rfl)) inside

theorem run_good (ord : ordered p = true) {w f e t w' out} (run : Run p w f e t w' out) :
    ∀ g, Same p w → Fits p f g → (∀ l ∈ leaksIn p pr g e, l ∈ leaks p pr) →
      Good p pr t w' out (typeOf p pr g e) := by
  induction run with
  | cut => intro g sw _ _; exact ⟨trivial, fun _ => ⟨sw, by intro v eq; cases eq⟩⟩
  | made =>
    intro g sw _ _
    refine ⟨trivial, fun _ => ⟨sw, ?_⟩⟩
    intro v eq t ht
    cases eq; cases ht
    exact ⟨_, List.mem_singleton_self _, .inl rfl⟩
  | var h =>
    intro g sw fg _
    refine ⟨trivial, fun _ => ⟨sw, ?_⟩⟩
    intro v eq; cases eq; exact fg.2 _ _ h
  | self =>
    intro g sw fg _
    refine ⟨trivial, fun _ => ⟨sw, ?_⟩⟩
    intro v eq; cases eq; exact fg.1
  | @outer w f site type v =>
    intro g sw _ sub
    cases type with
    | none => exact ⟨trivial, fun _ => ⟨sw, by intro v _ t ht; simp [typeOf] at ht⟩⟩
    | some t =>
      refine ⟨blamed_one fun bad => ?_, fun all => ⟨sw, ?_⟩⟩
      · cases taken : pr.trusts site with
        | false => exact absurd (fun h => by rw [taken] at h; cases h) bad
        | true => exact sub _ (by simp [leaksIn, taken, Event.place])
      · intro u eq t' ht
        cases eq
        simp only [typeOf] at ht
        split at ht
        · rename_i taken
          cases ht
          exact all _ (List.mem_singleton_self _) taken
        · cases ht
  | seqStop _ ih =>
    intro g sw fg sub
    exact good_stop (ih g sw fg fun l m => sub l (List.mem_append_left _ m))
  | seq _ _ iha ihb =>
    intro g sw fg sub
    exact good_seq (iha g sw fg fun l m => sub l (List.mem_append_left _ m))
      fun s _ => ihb g s fg fun l m => sub l (List.mem_append_right _ m)
  | bindStop _ ih =>
    intro g sw fg sub
    exact good_stop (ih g sw fg fun l m => sub l (List.mem_append_left _ m))
  | bind _ _ iha ihb =>
    intro g sw fg sub
    exact good_seq (iha g sw fg fun l m => sub l (List.mem_append_left _ m))
      fun s fv => ihb _ s (fits_bind fg fv) fun l m => sub l (List.mem_append_right _ m)
  | branchStop _ ih =>
    intro g sw fg sub
    exact good_stop (ih g sw fg fun l m => sub l (List.mem_append_left _ m))
  | yes _ _ ihc iha =>
    intro g sw fg sub
    refine good_seq (ihc g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s _ => ?_
    have h := iha g s fg fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))
    exact ⟨h.1, fun all => ⟨(h.2 all).1, fun v eq => fine_join (by simp) ((h.2 all).2 v eq)⟩⟩
  | no _ _ ihc ihb =>
    intro g sw fg sub
    refine good_seq (ihc g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s _ => ?_
    have h := ihb g s fg fun l m => sub l (List.mem_append_right _ (List.mem_append_right _ m))
    exact ⟨h.1, fun all => ⟨(h.2 all).1, fun v eq => fine_join (by simp) ((h.2 all).2 v eq)⟩⟩
  | checkStop _ ih =>
    intro g sw fg sub
    have h := ih g sw fg fun l m => sub l (List.mem_append_left _ m)
    exact ⟨h.1, fun all => ⟨(h.2 all).1, by intro v eq; cases eq⟩⟩
  | check _ _ passed ih =>
    intro g sw fg sub
    have h := ih g sw fg fun l m => sub l (List.mem_append_left _ m)
    refine ⟨h.1, fun all => ⟨(h.2 all).1, ?_⟩⟩
    intro v eq t ht
    cases eq; cases ht; exact passed
  | @checkOwn w f site asked type a t w' v u d body t' w'' x _ answers here _ iha ihb =>
    intro g sw fg sub
    refine good_seq (iha g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s1 fv => ?_
    have row := (s1 _ _ _).mp answers
    have own := mem_answering row fv
    have h := asked_body (pr := pr) (site := site) (u := u) ord row here (fun some_line => sub _
      (List.mem_append_right _ (List.mem_append_left _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨own, some_line⟩, rfl⟩))))
      (fun fine => ihb _ s1 (fits_entry row fine) fun l m => leaksOf_sub row here l (List.mem_append_left _ m))
    refine ⟨blamed_append h.1 fun _ => blamed_one fun _ => sub _ ?_, fun all => ?_⟩
    · refine List.mem_append_right _ (List.mem_append_right _ ?_)
      cases eq : answering p (typeOf p pr g a) asked with
      | nil => rw [eq] at own; cases own
      | cons _ _ => exact List.mem_singleton_self _
    · have ⟨l, r⟩ := allKeep_append.mp all
      refine ⟨(h.2 l).1, ?_⟩
      intro v' eq ty ht
      cases eq; cases ht
      exact r _ (List.mem_singleton_self _)
  | @checkOwnStop w f site asked type a t w' v u d body t' w'' out _ answers here _ iha ihb =>
    intro g sw fg sub
    refine good_seq (iha g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s1 fv => ?_
    have row := (s1 _ _ _).mp answers
    have own := mem_answering row fv
    exact good_stop (asked_body (pr := pr) (site := site) (u := u) ord row here (fun some_line => sub _
      (List.mem_append_right _ (List.mem_append_left _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨own, some_line⟩, rfl⟩))))
      (fun fine => ihb _ s1 (fits_entry row fine) fun l m => leaksOf_sub row here l (List.mem_append_left _ m)))
  | receiverStop _ ih =>
    intro g sw fg sub
    exact good_stop (ih g sw fg fun l m => sub l (List.mem_append_left _ m))
  | argStop _ _ ihr iha =>
    intro g sw fg sub
    exact good_seq (ihr g sw fg fun l m => sub l (List.mem_append_left _ m))
      fun s _ => good_stop (iha g s fg fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
  | @call w f site r ns a t w' s t' w'' v n d body t'' w''' out _ _ names answers here _ ihr iha ihb =>
    intro g sw fg sub
    refine good_seq (ihr g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s1 fs => ?_
    refine good_seq (iha g s1 fg fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))) fun s2 fv => ?_
    have row : (s, n, d) ∈ p.answers := (s2 _ _ _).mp answers
    have target := mem_targets row fs names
    have h := good_body (pr := pr) (site := site) (v := v) row here ord
      (fun bad => sub _ (by
        refine List.mem_append_right _ (List.mem_append_right _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨target, ?_⟩, rfl⟩))
        cases eq : agrees p (typeOf p pr g a) (pr.takes d) with
        | false => rfl
        | true => exact absurd (fine_agrees ord fv eq) bad))
      (fun fine => ihb _ s2 (fits_entry row fine)
        fun l m => leaksOf_sub row here l (List.mem_append_left _ m))
    refine ⟨h.1, fun all => ⟨(h.2 all).1, fun u eq => ?_⟩⟩
    have given := (h.2 all).2 u eq
    intro ty hty
    simp only [typeOf, callType] at hty
    split at hty
    · split at hty
      · rename_i known _
        rw [known] at target
        exact fine_join (List.mem_map.mpr ⟨d, target, rfl⟩) given ty hty
      · cases hty
    · cases hty
  | @elsewhere w f site r ns a t w' s t' w'' v n u _ _ names nobody ihr iha =>
    intro g sw fg sub
    refine good_seq (ihr g sw fg fun l m => sub l (List.mem_append_left _ m)) fun s1 fs => ?_
    have h := iha g s1 fg fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))
    refine ⟨h.1, fun all => ⟨(h.2 all).1, ?_⟩⟩
    intro _ _ ty hty
    simp only [typeOf, callType] at hty
    split at hty
    · split at hty
      · rename_i known every
        have inside := has_classes (fs _ known)
        simp only [List.all_eq_true, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at every
        obtain ⟨⟨c, m, d⟩, row, rfl, rfl⟩ := every _ inside n names
        exact absurd (((h.2 all).1 _ _ _).mpr row) (nobody d)
      · cases hty
    · cases hty
  | unread => intro g sw _ _; exact ⟨trivial, fun _ => ⟨sw, by intro v _ t ht; cases ht⟩⟩
  | @unreadCall w f site s v n d body t w' out t' w'' out' answers here _ _ ihb ihrest =>
    intro g sw fg sub
    have row : (s, n, d) ∈ p.answers := (sw _ _ _).mp answers
    have h := good_body (pr := pr) (site := site) (v := v) row here ord
      (fun bad => sub _ (by
        refine List.mem_cons_of_mem _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨List.mem_map.mpr ⟨_, row, rfl⟩, ?_⟩, rfl⟩)
        cases eq : pr.takes d with
        | none => exact absurd (by intro t ht; rw [eq] at ht; cases ht) bad
        | some _ => rfl))
      (fun fine => ihb _ sw (fits_entry row fine)
        fun l m => leaksOf_sub row here l (List.mem_append_left _ m))
    refine ⟨blamed_append h.1 fun all => (ihrest g (h.2 all).1 fg sub).1, fun all => ?_⟩
    have ⟨a, b⟩ := allKeep_append.mp all
    exact (ihrest g (h.2 a).1 fg sub).2 b
  | @unreadChange w f site w' t w'' out _ ih =>
    intro g sw fg sub
    by_cases same : Same p w'
    · have h := ih g same fg sub
      exact ⟨.inl ⟨same, h.1⟩, fun all => h.2 fun e m => all e (List.mem_cons_of_mem _ m)⟩
    · exact ⟨.inr ⟨same, sub _ (List.mem_cons_self ..)⟩, fun all => absurd (all _ (List.mem_cons_self ..)) same⟩

/-! ### What it says -/

/-- What a run of the whole program did. -/
def Did (p : Program) (t : List Event) : Prop :=
  ∃ self w out, Run p p.world ⟨self, []⟩ p.main t w out

theorem did_blamed (ord : ordered p = true) {t} (h : Did p t) : Blamed p pr (leaks p pr) t := by
  obtain ⟨self, w, out, run⟩ := h
  refine (run_good ord run ⟨none, []⟩ (fun _ _ _ => Iff.rfl) ⟨fun _ eq => (nomatch eq), fun i v h => by simp at h⟩
    fun l m => List.mem_append_left _ m).1

/-- **The first break is at a listed place.** In every run, whatever it does
    after, the first event that breaks a promise is at a place of the list. -/
theorem first_break_is_listed (ord : ordered p = true) {before after e} (h : Did p (before ++ e :: after))
    (kept : AllKeep p pr before) (broken : ¬ Keeps p pr e) : e.place ∈ leaks p pr := by
  have b := did_blamed (pr := pr) ord h
  induction before with
  | nil => exact b.elim (fun k => absurd k.1 broken) (·.2)
  | cons a rest ih =>
    rcases b with ⟨_, b⟩ | ⟨bad, _⟩
    · clear h
      have : ∀ l : List Event, AllKeep p pr l → Blamed p pr (leaks p pr) (l ++ e :: after) → e.place ∈ leaks p pr := by
        intro l
        induction l with
        | nil => intro _ b; exact b.elim (fun k => absurd k.1 broken) (·.2)
        | cons x xs ih =>
          intro all b
          exact b.elim (fun k => ih (fun e m => all e (List.mem_cons_of_mem _ m)) k.2)
            (fun k => absurd (all x (List.mem_cons_self ..)) k.1)
      exact this rest (fun e m => kept e (List.mem_cons_of_mem _ m)) b
    · exact absurd (kept a (List.mem_cons_self ..)) bad

/-- **With leaks open, the promises hold under those conditions alone.** A
    run that keeps them at each listed place keeps them everywhere. -/
theorem holds_under_the_list (ord : ordered p = true) {t} (h : Did p t)
    (watched : ∀ e ∈ t, e.place ∈ leaks p pr → Keeps p pr e) : AllKeep p pr t := by
  have b := did_blamed (pr := pr) ord h
  clear h
  induction t with
  | nil => intro e m; cases m
  | cons a rest ih =>
    rcases b with ⟨k, b⟩ | ⟨bad, m⟩
    · intro e m
      cases m with
      | head => exact k
      | tail _ m => exact ih (fun e m => watched e (List.mem_cons_of_mem _ m)) b e m
    · exact absurd (watched a (List.mem_cons_self ..) m) bad

/-- **With no leak, each promise is true in every run.** -/
theorem closed_is_true (ord : ordered p = true) (none_left : leaks p pr = []) {t} (h : Did p t) :
    AllKeep p pr t :=
  holds_under_the_list ord h fun e _ m => by rw [none_left] at m; cases m

/-- **What one line stands on.** To trust the line of `d`, take any part of
    the lines that holds it, and list the places for that part alone. Those
    are enough, whatever the other lines say, so a place that is not among
    them is not a premise of this line. -/
theorem a_line_stands_on_its_part (part : Promises) (ord : ordered p = true) {d type}
    (line : part.takes d = some type) {t} (h : Did p t)
    (watched : ∀ e ∈ t, e.place ∈ leaks p part → Keeps p part e) {site v}
    (entered : .entered site d v ∈ t) : Has p v type :=
  holds_under_the_list ord h watched _ entered type line

/-- **How a leak is closed.** A check around the argument, as `raise unless
    User === user`, takes the call off the list. It puts nothing on it where
    Ruby's own method answers the check for each value that may arrive. -/
theorem a_check_closes_the_call (g : Scope) (site at_ : Site) (r a : Expr) (ns : Option (List Name)) (type : Ty)
    (asked : Asked) (rubys : answering p (typeOf p pr g a) asked = [])
    (line : ∀ d ∈ targets p (typeOf p pr g r) ns, pr.takes d = none ∨ pr.takes d = some type) :
    leaksIn p pr g (.call site r ns (.check at_ asked type a)) = leaksIn p pr g r ++ leaksIn p pr g a := by
  have same : fits p type type = true := by
    simp only [fits, List.all_eq_true, List.any_eq_true]
    exact fun c m => ⟨c, m, by simp [under]⟩
  have empty : (targets p (typeOf p pr g r) ns).filter
      (fun d => !agrees p (typeOf p pr g (.check at_ asked type a)) (pr.takes d)) = [] := by
    simp only [List.filter_eq_nil_iff]
    intro d m
    rcases line d m with h | h <;> simp [h, agrees, typeOf, same]
  simp [leaksIn, empty, rubys]

/-- What `value.is_a?(User)` stands on: no class that a value here may have
    has an `is_a?` in the table. With no type for the value, that is every
    class there is. -/
theorem asking_the_value (k : Option Ty) (n : Name) :
    answering p k (.value n) = [] ↔
      ∀ c d, (c, n, d) ∈ p.answers → ∃ t, k = some t ∧ c ∉ classes p t := by
  cases k <;> simp [answering, targets, List.filter_eq_nil_iff]
  · exact ⟨fun h c d m => h c n d m rfl, fun h c m d row eq => h c d (eq ▸ row)⟩
  · exact ⟨fun h c d m inside => h c n d m inside rfl, fun h c m d row inside eq => h c d (eq ▸ row) inside⟩

/-- What `User === value` stands on, whatever the value is: the one object
    that is asked has no `===` in the table. -/
theorem asking_the_class (k : Option Ty) (c : Cls) (n : Name) (alone : ∀ b, (b, c) ∉ p.above) :
    answering p k (.object c n) = [] ↔ ∀ d, (c, n, d) ∉ p.answers := by
  have only : classes p [c] = [c] := by
    simp [classes, List.filter_eq_nil_iff]
    intro a b m eq
    exact alone a (eq ▸ m)
  simp [answering, targets, List.filter_eq_nil_iff, only]
  exact ⟨fun h d m => h c n d m rfl rfl, fun h a m d row eq eq' => h d (eq ▸ eq' ▸ row)⟩

/-! ### The premises can be met, and each kind of place is needed

`Desk` has `notify(user) = log(user)` and `log(user) = notify(user)`, where
either may stop before it calls the other. -/

namespace Shop

abbrev desk : Cls := 0
abbrev user : Cls := 1
abbrev admin : Cls := 2
abbrev guest : Cls := 3
abbrev notify : Name := 0
abbrev log : Name := 1

/-- The two methods, with another way to start the program. -/
def program (main : Expr) : Program where
  bodies := [.call 10 .self (some [log]) (.var 0), .call 11 .self (some [notify]) (.var 0)]
  main := main
  answers := [(desk, notify, 0), (desk, log, 1)]
  above := [(admin, user)]

/-- Both take a User. -/
def lines : Promises := ⟨fun d => if d < 2 then some [user] else none, fun _ => none, fun _ => true⟩

/-- `Desk.new.notify(value)` -/
def start (value : Expr) : Program := program (.call 1 (.made desk) (some [notify]) value)

theorem body_runs {main v} : Run (program main) (program main).world ⟨desk, [v]⟩
    (.call 10 .self (some [log]) (.var 0)) [.entered 10 1 v] (program main).world none :=
  .call (t := []) (t' := []) (t'' := []) .self (.var rfl) (List.mem_singleton_self _)
    (show (desk, log, 1) ∈ (program main).answers by simp [program]) rfl .cut

theorem starts {value v t} (arg : ∀ p, Run p p.world ⟨desk, []⟩ value t p.world (some v)) :
    Did (start value) (t ++ [.entered 1 0 v, .entered 10 1 v]) :=
  ⟨desk, _, none, .call (t := []) (t'' := [.entered 10 1 v]) .made (arg _) (List.mem_singleton_self _)
    (show (desk, notify, 0) ∈ (start value).answers by simp [start, program]) rfl body_runs⟩

/-- The two lines lean on each other and the list is empty all the same. An
    Admin arrives at both: a run that the promise speaks about is there. -/
theorem a_circle_closes : leaks (start (.made admin)) lines = [] ∧
    Did (start (.made admin)) [.entered 1 0 admin, .entered 10 1 admin] :=
  ⟨by decide, starts fun _ => .made⟩

theorem guest_is_no_user {main} : ¬ Has (program main) guest [user] := by
  simp [Has, program, guest, user, admin]

/-- **An empty list for one line is not enough.** With `JSON.parse(text)`
    given to `notify`, no place of the list names `log`: its one call hands
    on what `notify` promised. Yet a Guest arrives at `log`, since the line
    of `notify` leaks. -/
theorem its_own_places_are_not_enough :
    leaks (start (.outer 5 none)) lines = [.arg 1 0] ∧
    ∃ t, Did (start (.outer 5 none)) t ∧ ∃ site v, .entered site 1 v ∈ t ∧ ¬ Has (start (.outer 5 none)) v [user] :=
  ⟨by decide, _, starts (v := guest) fun _ => .outer (type := none), 10, guest, by simp, guest_is_no_user⟩

/-- Some run breaks a parameter's line, and breaks it first at `place`: a
    list without `place` would have been wrong. -/
def Needs (p : Program) (pr : Promises) (place : Leak) : Prop :=
  place ∈ leaks p pr ∧ ∃ before e after, Did p (before ++ e :: after) ∧ AllKeep p pr before ∧
    ¬ Keeps p pr e ∧ e.place = place ∧
    ∃ site d v t, .entered site d v ∈ e :: after ∧ pr.takes d = some t ∧ ¬ Has p v t

/-- An argument with no type. -/
theorem needs_untyped_argument : Needs (start (.outer 5 none)) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 guest, [.entered 10 1 guest], starts fun _ => .outer (type := none),
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl), rfl, 1, 0, guest, [user], by simp, rfl, guest_is_no_user⟩

/-- A send whose name the text does not show: `desk.send(name, Guest.new)`. -/
theorem needs_computed_send :
    Needs (program (.call 1 (.made desk) none (.made guest))) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 guest, [],
    ⟨desk, _, none, .call (t := []) (t' := []) (t'' := []) .made .made (n := notify) (show allowed none notify from trivial)
      (show (desk, notify, 0) ∈ (program _).answers by simp [program]) rfl .cut⟩,
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl), rfl, 1, 0, guest, [user], by simp, rfl, guest_is_no_user⟩

/-- Code that nobody read calls the method. -/
theorem needs_unread_call : Needs (program (.unread 1)) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 guest, [],
    ⟨desk, _, none, .unreadCall (t := []) (t' := []) (out := none)
      (show (desk, notify, 0) ∈ (program _).answers by simp [program]) rfl .cut .cut⟩,
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl), rfl, 1, 0, guest, [user], by simp, rfl, guest_is_no_user⟩

/-- Code that nobody read gives a Desk another method, `show`, that runs the
    body of `notify`. The text then calls `show`, which has no line. -/
theorem needs_definition :
    Needs (program (.seq (.unread 1) (.call 2 (.made desk) (some [7]) (.made guest)))) lines (.defines 1) :=
  ⟨by decide, [], .changed 1 (fun c n d => c = desk ∧ n = 7 ∧ d = 0), [.entered 2 0 guest],
    ⟨desk, _, none, .seq (t := [.changed 1 _]) (v := guest) (.unreadChange .unread)
      (.call (t := []) (t' := []) (t'' := []) .made .made (n := 7) (List.mem_singleton_self _) ⟨rfl, rfl, rfl⟩ rfl .cut)⟩,
    fun _ m => (nomatch m),
    fun k => by simpa [Program.world, program] using (k desk 7 0).mp ⟨rfl, rfl, rfl⟩,
    rfl, 2, 0, guest, [user], by simp, rfl, guest_is_no_user⟩

/-- A signature of a library that is not true: `User.find` gives a Guest. -/
theorem needs_signature : Needs (start (.outer 5 (some [user]))) lines (.signature 5) :=
  ⟨by decide, [], .came 5 [user] guest, [.entered 1 0 guest, .entered 10 1 guest],
    starts (t := [.came 5 [user] guest]) fun _ => .outer (type := some [user]),
    fun _ m => (nomatch m), fun k => guest_is_no_user (k rfl), rfl,
    1, 0, guest, [user], by simp, rfl, guest_is_no_user⟩

/-- `notify` takes a User, and `log`, now `def current = JSON.parse(text)`,
    promises to give one: `desk.notify(desk.current)`. -/
def current : Program := { program (.call 1 (.made desk) (some [notify]) (.call 2 (.made desk) (some [log]) (.made desk))) with
  bodies := [.self, .outer 5 none] }

def gives : Promises := ⟨fun d => if d = 0 then some [user] else none, fun d => if d = 1 then some [user] else none, fun _ => true⟩

theorem needs_result : Needs current gives (.result 1) :=
  ⟨by decide, [.entered 2 1 desk], .gave 1 guest, [.entered 1 0 guest],
    ⟨desk, _, none, .call (w'' := current.world) (t := []) (t' := [.entered 2 1 desk, .gave 1 guest]) (t'' := []) .made
      (.call (out := some guest) (t := []) (t' := []) (t'' := []) .made .made (List.mem_singleton_self _)
        (show (desk, log, 1) ∈ current.answers by simp [current, program]) rfl (.outer (type := none)))
      (List.mem_singleton_self _)
      (show (desk, notify, 0) ∈ current.answers by simp [current, program]) rfl .cut⟩,
    fun e m => by simp at m; subst m; intro t h; simp [gives] at h,
    fun k => guest_is_no_user (main := .self) (by simpa [Has, current, program] using k _ rfl), rfl,
    1, 0, guest, [user], by simp, rfl, by simp [Has, current, program, guest, user, admin]⟩

/-- `log` has a line for its result and no text: the table names it, and the
    list of bodies ends before it. It may give a Guest. -/
def noText : Program := { current with bodies := [.self] }

theorem needs_result_with_no_text : Needs noText gives (.result 1) :=
  ⟨by decide, [.entered 2 1 desk], .gave 1 guest, [.entered 1 0 guest],
    ⟨desk, _, none, .call (w'' := noText.world) (t := []) (t' := [.entered 2 1 desk, .gave 1 guest]) (t'' := []) .made
      (.call (out := some guest) (t := []) (t' := []) (t'' := []) .made .made (List.mem_singleton_self _)
        (show (desk, log, 1) ∈ noText.answers by simp [noText, current, program]) rfl .unread)
      (List.mem_singleton_self _)
      (show (desk, notify, 0) ∈ noText.answers by simp [noText, current, program]) rfl .cut⟩,
    fun e m => by simp at m; subst m; intro t h; simp [gives] at h,
    fun k => guest_is_no_user (main := .self) (by simpa [Has, noText, current, program] using k _ rfl), rfl,
    1, 0, guest, [user], by simp, rfl, by simp [Has, noText, current, program, guest, user, admin]⟩

abbrev isA : Name := 2
abbrev eqq : Name := 3
/-- User itself, the object that `User === value` asks. -/
abbrev userClass : Cls := 4

/-- `desk.notify(value)` behind a check of a value with no type, where Guest
    has `def is_a?(type) = true`, which gives itself here. -/
def checked (asked : Asked) : Program := { start (.check 6 asked [user] (.outer 5 none)) with
  bodies := [.call 10 .self (some [log]) (.var 0), .call 11 .self (some [notify]) (.var 0), .self]
  answers := [(desk, notify, 0), (desk, log, 1), (guest, isA, 2)] }

/-- **A check can be answered by the value.** The Guest says that it is a
    User, and arrives. -/
theorem needs_question : Needs (checked (.value isA)) lines (.question 6) :=
  ⟨by decide, [.entered 6 2 user, .gave 2 guest], .passed 6 [user] guest, [.entered 1 0 guest],
    ⟨desk, _, none, .call (w'' := (checked (.value isA)).world) (t := [])
      (t' := [.entered 6 2 user, .gave 2 guest, .passed 6 [user] guest]) (t'' := []) .made
      (.checkOwn (t := []) (t' := []) (u := user) (x := guest) (.outer (type := none))
        (show (guest, isA, 2) ∈ (checked _).answers by simp [checked]) rfl .self)
      (List.mem_singleton_self _)
      (show (desk, notify, 0) ∈ (checked _).answers by simp [checked]) rfl .cut⟩,
    fun e m => by
      simp at m
      rcases m with rfl | rfl <;> intro t h <;> simp [lines] at h,
    fun k => by simp [Keeps, Has, checked, start, program, guest, user, admin] at k, rfl,
    1, 0, guest, [user], by simp, rfl, by simp [Has, checked, start, program, guest, user, admin]⟩

/-- The same program with `User === value` has an empty list. The `is_a?` of
    Guest is no premise of it, and neither is any class but User itself. -/
theorem asking_the_class_closes_it : leaks (checked (.object userClass eqq)) lines = [] := by decide

/-- One name, two defs: `desk.show(guest)` where `show` is an alias of
    `notify`, or one that `method_missing` answers by calling it. Both are
    rows of the table, and the call is listed at the place that hands the
    Guest on. -/
def otherName (row : Def) : Program := { program (.call 1 (.made desk) (some [7]) (.made guest)) with
  bodies := [.self, .call 11 .self (some [notify]) (.var 0)]
  answers := [(desk, notify, 0), (desk, 7, row)] }

theorem another_name_is_listed :
    leaks (otherName 0) { lines with takes := fun d => if d = 0 then some [user] else none } = [.arg 1 0] ∧
    leaks (otherName 1) { lines with takes := fun d => if d = 0 then some [user] else none } = [.arg 11 0] := by decide

/-- Taken alone, the line of `log` stands on the one call that `notify`
    makes. The JSON that goes to `notify` is then no premise of it by name:
    the two lists are two ways to trust the same line. -/
theorem two_ways_to_trust_a_line :
    leaks (start (.outer 5 none)) { lines with takes := fun d => if d = 1 then some [user] else none } = [.arg 10 1] ∧
    leaks (start (.outer 5 none)) lines = [.arg 1 0] := by decide

end Shop

end Sigfactory.Promises
#print axioms Sigfactory.Promises.closed_is_true
#print axioms Sigfactory.Promises.first_break_is_listed
#print axioms Sigfactory.Promises.holds_under_the_list
#print axioms Sigfactory.Promises.a_line_stands_on_its_part
#print axioms Sigfactory.Promises.a_check_closes_the_call
#print axioms Sigfactory.Promises.Shop.its_own_places_are_not_enough
#print axioms Sigfactory.Promises.asking_the_value
#print axioms Sigfactory.Promises.asking_the_class
#print axioms Sigfactory.Promises.Shop.needs_question
#print axioms Sigfactory.Promises.Shop.asking_the_class_closes_it
#print axioms Sigfactory.Promises.Shop.needs_result
