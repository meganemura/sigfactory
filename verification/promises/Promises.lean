/-
  A type written as a promise, and the places where it can leak.

  `def notify(user)` with `(User) -> void` written by a person or an agent
  is a promise: nothing but a User arrives there. So is `@user: User`: no
  read of the variable gives anything else. This file says what a program
  can do (`Run`), lists from the text alone the places where a promise can
  break (`leaks`), and proves that the first promise a run breaks breaks at
  a listed place (`first_break_is_listed`). `Run` knows neither the promises
  nor the list, so the list being complete is what is proved here and not
  what is assumed.

  Boundary: one parameter and locals written once, results, instance
  variables, calls by a name that the text shows or computes, a rescue, and
  code that nobody read. No blocks. That a Ruby text is the `Program` here,
  with the methods that answer each name, is trusted; README.md lists it.
-/

namespace Sigfactory.Promises

abbrev Cls := Nat
abbrev Name := Nat
abbrev Def := Nat
abbrev Site := Nat
abbrev Var := Nat

/-- A union of classes. A type says the class of a value and nothing else. -/
abbrev Ty := List Cls

/-- An object. Two of one class are told apart, since each has variables of
    its own. -/
structure Obj where
  id : Nat
  cls : Cls
  deriving DecidableEq, Repr

/-- Whom a check asks. `value.is_a?(User)` asks the value, whose class may
    have an `is_a?` of its own. `User === value` asks the class, which is an
    object of a class `c` that it has to itself. -/
inductive Asked where
  | value (n : Name)
  | object (c : Cls) (n : Name)
  deriving Repr

inductive Expr where
  /-- A literal, nil, or an object that no `initialize` ran on, as
      `allocate` gives. -/
  | made (c : Cls)
  /-- `User.new(arg)`: an object, and a call of `init` on it. -/
  | new (site : Site) (c : Cls) (init : Name) (arg : Expr)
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
  /-- `begin body; rescue; other; end` -/
  | rescue (body other : Expr)
  /-- `raise unless value.is_a?(User)`, or `raise unless User === value`, and
      then the value. -/
  | check (site : Site) (asked : Asked) (type : Ty) (value : Expr)
  /-- `receiver.name(arg)`. `names` holds the names a `send` can take, or is
      none where the text does not show them. -/
  | call (site : Site) (receiver : Expr) (names : Option (List Name)) (arg : Expr)
  /-- `@x`, where the receiver is self and one name is there, or
      `receiver.instance_variable_get(name)`, with none as for a call. -/
  | read (site : Site) (receiver : Expr) (vars : Option (List Var))
  /-- `@x = value`, or `receiver.instance_variable_set(name, value)`. -/
  | store (site : Site) (receiver : Expr) (vars : Option (List Var)) (value : Expr)
  /-- `@x ||= value` -/
  | memo (site : Site) (x : Var) (value : Expr)
  /-- Code that nobody read, as a gem that is given a method's name: it may
      call anything with anything, may write and take away any instance
      variable, and may define methods. It does not write a local of the
      code around it. An `eval` can, so there each read of a local has to be
      an `outer` value with no type. -/
  | unread (site : Site)
  deriving Repr

def Expr.isSelf : Expr → Bool
  | .self => true
  | _ => false

structure Program where
  /-- The body of each def. One that is in `answers` alone has no text
      (`Program.body`). -/
  bodies : List Expr
  main : Expr
  /-- `(c, n, d)`: an object of class `c` answers `n` with the def `d`. -/
  answers : List (Cls × Name × Def)
  /-- `(c, b)`: `b` is above `c`. -/
  above : List (Cls × Cls)
  /-- The class of nil, which a variable gives before its first write. -/
  nil : Cls

/-- What a def runs. One with no text here, as a method written in C, is
    code that nobody read, at place 0. -/
def Program.body (p : Program) (d : Def) : Expr := p.bodies[d]?.getD (.unread 0)

/-- What is written by hand. A place with no line is not promised. The last
    four say which variables have a value when. A person seldom writes them:
    they are there for a tool to try. A wrong one is on the list at the call
    that shows it, so each way into the program has to be a call in it. -/
structure Promises where
  takes : Def → Option Ty
  gives : Def → Option Ty
  /-- Whether the signature at the place of an `outer` value is taken. -/
  trusts : Site → Bool
  /-- `(c, x, t)`: in an object of class `c`, `@x` is a `t`. A line of a
      class is here for each class below it too, since they share `@x`. -/
  holds : List (Cls × Var × Ty) := []
  /-- The variables that each finished object of the class has written, as
      its `initialize` does. -/
  full : Cls → List Var := fun _ => []
  /-- Whether the def runs on finished objects alone. -/
  whole : Def → Bool := fun _ => false
  /-- The variables that are written on self before the def runs, as a
      callback in front of an action does. -/
  ready : Def → List Var := fun _ => []
  /-- The variables that are written on self when the def comes back. -/
  leaves : Def → List Var := fun _ => []

/-! ### What a run does -/

/-- Which def answers a name now. Code that nobody read can change it. -/
abbrev World := Cls → Name → Def → Prop

def Program.world (p : Program) : World := fun c n d => (c, n, d) ∈ p.answers

/-- The methods there are now, and what each variable of each object holds,
    none before its first write. -/
structure State where
  world : World
  store : Obj → Var → Option Obj

def Program.start (p : Program) : State := ⟨p.world, fun _ _ => none⟩

def State.put (s : State) (o : Obj) (x : Var) (v : Option Obj) : State :=
  ⟨s.world, fun o' x' => if o' = o ∧ x' = x then v else s.store o' x'⟩

/-- An object as an event sees it: its class, and which variables have been
    written. -/
structure Seen where
  cls : Cls
  has : Var → Bool

def State.seen (s : State) (o : Obj) : Seen := ⟨o.cls, fun x => (s.store o x).isSome⟩

/-- What a run did, in order. -/
inductive Event where
  | entered (site : Site) (d : Def) (v : Seen)
  /-- The self that the def was entered with. -/
  | began (site : Site) (d : Def) (self : Seen)
  | gave (d : Def) (v : Seen)
  /-- The self when the def came back. -/
  | left (d : Def) (self : Seen)
  | built (site : Site) (v : Seen)
  | came (site : Site) (type : Ty) (v : Seen)
  | passed (site : Site) (type : Ty) (v : Seen)
  | stored (site : Site) (c : Cls) (x : Var) (v : Seen)
  /-- A read of a variable that has no value. It gives nil. -/
  | unset (site : Site) (c : Cls) (x : Var)
  | changed (site : Site) (w : World)
  /-- `remove_instance_variable` -/
  | wiped (site : Site)

structure Frame where
  self : Obj
  locals : List Obj

def allowed : Option (List Nat) → Nat → Prop
  | none, _ => True
  | some ns, n => n ∈ ns

/-- Whether a check on `v` asks `o`. -/
def Asked.asks (v o : Obj) : Asked → Prop
  | .value _ => o = v
  | .object c _ => o.cls = c

def Asked.name : Asked → Name
  | .value n | .object _ n => n

def came (site : Site) (v : Seen) : Option Ty → List Event
  | none => []
  | some t => [.came site t v]

def ended (d : Def) (s : State) (self : Obj) : Option Obj → List Event
  | none => []
  | some v => [.gave d (s.seen v), .left d (s.seen self)]

/-- What entering a def, its body, and its end leave behind. -/
def around (site : Site) (d : Def) (s : State) (self v : Obj) (body : List Event) (s' : State)
    (out : Option Obj) : List Event :=
  .entered site d (s.seen v) :: .began site d (s.seen self) :: (body ++ ended d s' self out)

/-- The runs of an expression, with what each did. The end is none where the
    run raised, or where we stop looking: `cut` may end any run anywhere, so a
    run that never ends is here with each of its beginnings, and a `rescue`
    may go on from each of them. -/
inductive Run (p : Program) : State → Frame → Expr → List Event → State → Option Obj → Prop where
  | cut {s f e} : Run p s f e [] s none
  | made {s f c i} : Run p s f (.made c) [] s (some ⟨i, c⟩)
  | var {s f i v} : f.locals[i]? = some v → Run p s f (.var i) [] s (some v)
  | self {s f} : Run p s f .self [] s (some f.self)
  | outer {s f site type v} : Run p s f (.outer site type) (came site (s.seen v) type) s (some v)
  | seqStop {s f a b t s'} : Run p s f a t s' none → Run p s f (.seq a b) t s' none
  | seq {s f a b t s' v t' s'' out} :
      Run p s f a t s' (some v) → Run p s' f b t' s'' out → Run p s f (.seq a b) (t ++ t') s'' out
  | bindStop {s f a b t s'} : Run p s f a t s' none → Run p s f (.bind a b) t s' none
  | bind {s f a b t s' v t' s'' out} :
      Run p s f a t s' (some v) → Run p s' ⟨f.self, v :: f.locals⟩ b t' s'' out →
      Run p s f (.bind a b) (t ++ t') s'' out
  | branchStop {s f c a b t s'} : Run p s f c t s' none → Run p s f (.branch c a b) t s' none
  | yes {s f c a b t s' v t' s'' out} :
      Run p s f c t s' (some v) → Run p s' f a t' s'' out → Run p s f (.branch c a b) (t ++ t') s'' out
  | no {s f c a b t s' v t' s'' out} :
      Run p s f c t s' (some v) → Run p s' f b t' s'' out → Run p s f (.branch c a b) (t ++ t') s'' out
  | rescueNot {s f a b t s' out} : Run p s f a t s' out → Run p s f (.rescue a b) t s' out
  /-- What the body did before it raised stays done. -/
  | rescue {s f a b t s' t' s'' out} :
      Run p s f a t s' none → Run p s' f b t' s'' out → Run p s f (.rescue a b) (t ++ t') s'' out
  | checkStop {s f site asked type a t s' out} :
      Run p s f a t s' out → Run p s f (.check site asked type a) t s' none
  /-- Ruby's own method answers, by the class of the value. -/
  | check {s f site asked type a t s' v o} :
      Run p s f a t s' (some v) → asked.asks v o → (∀ d, ¬ s'.world o.cls asked.name d) →
      (∃ c ∈ type, v.cls = c ∨ (v.cls, c) ∈ p.above) →
      Run p s f (.check site asked type a) (t ++ [.passed site type (s'.seen v)]) s' (some v)
  /-- A def answers in its place. It is given some object `u`, does what its
      body does, and may say yes of any value. -/
  | checkOwn {s f site asked type a t s' v o u d body t' s'' x} :
      Run p s f a t s' (some v) → asked.asks v o → s'.world o.cls asked.name d → p.body d = body →
      Run p s' ⟨o, [u]⟩ body t' s'' (some x) →
      Run p s f (.check site asked type a)
        (t ++ (around site d s' o u t' s'' (some x) ++ [.passed site type (s''.seen v)])) s'' (some v)
  /-- The def that answers said no, raised, or never came back. -/
  | checkOwnStop {s f site asked type a t s' v o u d body t' s'' out} :
      Run p s f a t s' (some v) → asked.asks v o → s'.world o.cls asked.name d → p.body d = body →
      Run p s' ⟨o, [u]⟩ body t' s'' out →
      Run p s f (.check site asked type a) (t ++ around site d s' o u t' s'' out) s'' none
  | receiverStop {s f site r ns a t s'} : Run p s f r t s' none → Run p s f (.call site r ns a) t s' none
  | argStop {s f site r ns a t s' o t' s''} :
      Run p s f r t s' (some o) → Run p s' f a t' s'' none → Run p s f (.call site r ns a) (t ++ t') s'' none
  /-- The call runs a def of the program. -/
  | call {s f site r ns a t s' o t' s'' v n d body t'' s''' out} :
      Run p s f r t s' (some o) → Run p s' f a t' s'' (some v) →
      allowed ns n → s''.world o.cls n d → p.body d = body →
      Run p s'' ⟨o, [v]⟩ body t'' s''' out →
      Run p s f (.call site r ns a) (t ++ (t' ++ around site d s'' o v t'' s''' out)) s''' out
  /-- The call runs a method that is not of the program. What such a method
      does to the program is an `unread` of its own. -/
  | elsewhere {s f site r ns a t s' o t' s'' v n u} :
      Run p s f r t s' (some o) → Run p s' f a t' s'' (some v) →
      allowed ns n → (∀ d, ¬ s''.world o.cls n d) →
      Run p s f (.call site r ns a) (t ++ t') s'' (some u)
  | newStop {s f site c init a t s'} : Run p s f a t s' none → Run p s f (.new site c init a) t s' none
  | newRaised {s f site c init a t s' v i d body t' s''} :
      Run p s f a t s' (some v) → s'.world c init d → p.body d = body →
      Run p s' ⟨⟨i, c⟩, [v]⟩ body t' s'' none →
      Run p s f (.new site c init a) (t ++ around site d s' ⟨i, c⟩ v t' s'' none) s'' none
  | new {s f site c init a t s' v i d body t' s'' x} :
      Run p s f a t s' (some v) → s'.world c init d → p.body d = body →
      Run p s' ⟨⟨i, c⟩, [v]⟩ body t' s'' (some x) →
      Run p s f (.new site c init a)
        (t ++ (around site d s' ⟨i, c⟩ v t' s'' (some x) ++ [.built site (s''.seen ⟨i, c⟩)])) s'' (some ⟨i, c⟩)
  /-- No def of the program is the `initialize` of the class. -/
  | newPlain {s f site c init a t s' v i} :
      Run p s f a t s' (some v) → (∀ d, ¬ s'.world c init d) →
      Run p s f (.new site c init a) (t ++ [.built site (s'.seen ⟨i, c⟩)]) s' (some ⟨i, c⟩)
  | readStop {s f site r xs t s'} : Run p s f r t s' none → Run p s f (.read site r xs) t s' none
  | read {s f site r xs t s' o x v} :
      Run p s f r t s' (some o) → allowed xs x → s'.store o x = some v →
      Run p s f (.read site r xs) t s' (some v)
  | readUnset {s f site r xs t s' o x i} :
      Run p s f r t s' (some o) → allowed xs x → s'.store o x = none →
      Run p s f (.read site r xs) (t ++ [.unset site o.cls x]) s' (some ⟨i, p.nil⟩)
  | storeTo {s f site r xs a t s'} : Run p s f r t s' none → Run p s f (.store site r xs a) t s' none
  | storeStop {s f site r xs a t s' o t' s''} :
      Run p s f r t s' (some o) → Run p s' f a t' s'' none → Run p s f (.store site r xs a) (t ++ t') s'' none
  | store {s f site r xs a t s' o t' s'' v x} :
      Run p s f r t s' (some o) → Run p s' f a t' s'' (some v) → allowed xs x →
      Run p s f (.store site r xs a)
        (t ++ (t' ++ [.stored site o.cls x ((s''.put o x (some v)).seen v)])) (s''.put o x (some v)) (some v)
  /-- A value that is not nil stays. -/
  | memoKept {s f site x a v} :
      s.store f.self x = some v → v.cls ≠ p.nil → Run p s f (.memo site x a) [] s (some v)
  | memoStop {s f site x a t s'} : Run p s f a t s' none → Run p s f (.memo site x a) t s' none
  /-- The variable had no value, nil, or false. -/
  | memo {s f site x a t s' v} :
      Run p s f a t s' (some v) →
      Run p s f (.memo site x a) (t ++ [.stored site f.self.cls x ((s'.put f.self x (some v)).seen v)])
        (s'.put f.self x (some v)) (some v)
  | unread {s f site u} : Run p s f (.unread site) [] s (some u)
  | unreadCall {s f site o v n d body t s' out t' s'' out'} :
      s.world o.cls n d → p.body d = body → Run p s ⟨o, [v]⟩ body t s' out →
      Run p s' f (.unread site) t' s'' out' →
      Run p s f (.unread site) (around site d s o v t s' out ++ t') s'' out'
  | unreadChange {s f site w' t s'' out} :
      Run p ⟨w', s.store⟩ f (.unread site) t s'' out → Run p s f (.unread site) (.changed site w' :: t) s'' out
  | unreadStore {s f site o x v t s'' out} :
      Run p (s.put o x (some v)) f (.unread site) t s'' out →
      Run p s f (.unread site) (.stored site o.cls x ((s.put o x (some v)).seen v) :: t) s'' out
  | unreadWipe {s f site o x t s'' out} :
      Run p (s.put o x none) f (.unread site) t s'' out → Run p s f (.unread site) (.wiped site :: t) s'' out

/-! ### When an event keeps the promises -/

def Kind (p : Program) (c : Cls) (t : Ty) : Prop := ∃ b ∈ t, c = b ∨ (c, b) ∈ p.above

/-- Each variable that a finished object of the class has is written. -/
def Full (pr : Promises) (v : Seen) : Prop := ∀ x ∈ pr.full v.cls, v.has x = true

/-- A value is what a type says: of such a class, and finished. -/
def Has (p : Program) (pr : Promises) (v : Seen) (t : Ty) : Prop := Kind p v.cls t ∧ Full pr v

/-- nil, which has no variables. -/
def Program.nothing (p : Program) : Seen := ⟨p.nil, fun _ => false⟩

/-- An event keeps the promises: the value is one that the line promises, a
    value of a library is what its signature says, what passed a check is what
    the check says, the variables that are said to have a value have one, and
    no name got another def and no variable lost its value. -/
def Keeps (p : Program) (pr : Promises) : Event → Prop
  | .entered _ d v => ∀ t, pr.takes d = some t → Has p pr v t
  | .began _ d self => (∀ x ∈ pr.ready d, self.has x = true) ∧ (pr.whole d = true → Full pr self)
  | .gave d v => ∀ t, pr.gives d = some t → Has p pr v t
  | .left d self => ∀ x ∈ pr.leaves d, self.has x = true
  | .built _ v => Full pr v
  | .came site t v => pr.trusts site = true → Has p pr v t
  | .passed _ t v => Has p pr v t
  | .stored _ c x v => ∀ t, (c, x, t) ∈ pr.holds → Has p pr v t
  | .unset _ c x => ∀ t, (c, x, t) ∈ pr.holds → Has p pr p.nothing t
  | .changed _ w => ∀ c n d, w c n d ↔ p.world c n d
  | .wiped _ => False

/-! ### The list, from the text alone -/

/-- A place where a promise can break, named so that a person can go there. -/
inductive Leak where
  /-- This place may hand the def another value. -/
  | arg (site : Site) (d : Def)
  /-- The body of the def may give another value. -/
  | result (d : Def)
  /-- A library's signature is taken at its word here. -/
  | signature (site : Site)
  /-- The check here may be answered by a method that is not Ruby's own, or
      may pass an object that is not finished. -/
  | question (site : Site)
  /-- This place may write another value to a variable. -/
  | store (site : Site)
  /-- This read may come before the first write, and nil is not promised. -/
  | early (site : Site)
  /-- This place may run the def on an object that lacks a variable. -/
  | unready (site : Site) (d : Def)
  /-- The def may come back without a write that it is said to do. -/
  | unwritten (d : Def)
  /-- `initialize` may leave out a variable here. -/
  | unbuilt (site : Site)
  /-- Unread code here may define methods or take a variable away. -/
  | defines (site : Site)
  deriving DecidableEq, Repr

def Event.place : Event → Leak
  | .entered site d _ => .arg site d
  | .began site d _ => .unready site d
  | .gave d _ => .result d
  | .left d _ => .unwritten d
  | .built site _ => .unbuilt site
  | .came site _ _ => .signature site
  | .passed site _ _ => .question site
  | .stored site _ _ _ => .store site
  | .unset site _ _ => .early site
  | .changed site _ | .wiped site => .defines site

def under (p : Program) (c b : Cls) : Bool := c == b || p.above.contains (c, b)

/-- Every value of the first type is one of the second. -/
def fits (p : Program) (a b : Ty) : Bool := a.all fun c => b.any fun d => under p c d

/-- The classes a value of the type can have. -/
def classes (p : Program) (t : Ty) : List Cls :=
  t ++ (p.above.filter fun e => t.contains e.2).map (·.1)

/-- Whether a value of what is known can have the class. -/
def reaches (p : Program) (known : Option Ty) (c : Cls) : Bool :=
  match known with
  | none => true
  | some t => (classes p t).contains c

def admits (ns : Option (List Nat)) (n : Nat) : Bool :=
  match ns with
  | none => true
  | some ns => ns.contains n

/-- The defs a call may run. With no type for the receiver, each that has
    the name. -/
def targets (p : Program) (receiver : Option Ty) (ns : Option (List Name)) : List Def :=
  (p.answers.filter fun row => reaches p receiver row.1 && admits ns row.2.1).map (·.2.2)

/-- The defs that may answer a check in place of Ruby's own method. -/
def answering (p : Program) (value : Option Ty) : Asked → List Def
  | .value n => targets p value (some [n])
  | .object c n => targets p (some [c]) (some [n])

/-- The defs that are the `initialize` of the very class. -/
def builders (p : Program) (c : Cls) (init : Name) : List Def :=
  (p.answers.filter fun row => row.1 == c && row.2.1 == init).map (·.2.2)

/-- Each type of a list joined, none where one is not known. -/
def join : List (Option Ty) → Option Ty
  | [] => some []
  | none :: _ => none
  | some t :: rest => (join rest).map (t ++ ·)

/-- Whether a def of the program answers each such call, whatever class the
    receiver has. -/
def answered (p : Program) (t : Ty) (ns : List Name) : Bool :=
  (classes p t).all fun c => ns.all fun n => p.answers.any fun row => row.1 == c && row.2.1 == n

/-- What a call gives: known where the class of the receiver and the name
    are, each such class answers, and each def that answers has a line. -/
def callType (p : Program) (pr : Promises) (receiver : Option Ty) (ns : Option (List Name)) : Option Ty :=
  match receiver, ns with
  | some t, some ns => if answered p t ns then join ((targets p (some t) (some ns)).map pr.gives) else none
  | _, _ => none

/-- What a call surely wrote on its receiver when it came back. -/
def callWrites (p : Program) (pr : Promises) (receiver : Option Ty) (ns : Option (List Name)) : List Var :=
  match receiver, ns with
  | some t, some ns =>
    if answered p t ns then
      match targets p (some t) (some ns) with
      | [] => []
      | d :: ds => (pr.leaves d).filter fun x => ds.all fun d => (pr.leaves d).contains x
    else []
  | _, _ => []

/-- The type of a variable in an object of the class. -/
def varType (pr : Promises) (c : Cls) (x : Var) : Option Ty :=
  (pr.holds.find? fun row => row.1 == c && row.2.1 == x).map (·.2.2)

def readType (p : Program) (pr : Promises) (receiver : Option Ty) (xs : Option (List Var)) : Option Ty :=
  match receiver, xs with
  | some t, some xs => join ((classes p t).flatMap fun c => xs.map (varType pr c))
  | _, _ => none

/-- The lines of the variables that a read or a write may reach. -/
def lines (p : Program) (pr : Promises) (receiver : Option Ty) (xs : Option (List Var)) : List (Cls × Var × Ty) :=
  pr.holds.filter fun row => reaches p receiver row.1 && admits xs row.2.1

/-- A type without nil, for a value that is known not to be nil. -/
def notNil (p : Program) (t : Ty) : Ty :=
  if p.above.any (·.2 == p.nil) then t else t.filter (· != p.nil)

/-- The text around an expression: the def it is in, the types of its locals,
    and what is known of the variables of self. -/
structure Scope where
  self : Option Ty
  locals : List (Option Ty)
  /-- The variables that surely have a value here. -/
  has : List Var := []
  /-- Whether self is a finished object from the start. -/
  whole : Bool := false

/-- Whether self is a finished object here. -/
def finished (p : Program) (pr : Promises) (g : Scope) : Bool :=
  g.whole || match g.self with
    | none => false
    | some t => (classes p t).all fun c => (pr.full c).all g.has.contains

/-- What surely has a value on self once the expression came back. -/
def after (p : Program) (pr : Promises) (self : Option Ty) : List Var → Expr → List Var
  | has, .made _ | has, .var _ | has, .self | has, .outer _ _ | has, .unread _ => has
  | has, .new _ _ _ a => after p pr self has a
  | has, .seq a b | has, .bind a b => after p pr self (after p pr self has a) b
  | has, .branch c a b =>
    let h := after p pr self has c
    (after p pr self h a).filter (after p pr self h b).contains
  | has, .rescue a b => (after p pr self has a).filter (after p pr self has b).contains
  | has, .check _ _ _ a => after p pr self has a
  | has, .call _ r ns a =>
    (if r.isSelf then callWrites p pr self ns else []) ++ after p pr self (after p pr self has r) a
  | has, .read _ r _ => after p pr self has r
  | has, .store _ r xs a =>
    (match xs with | some [x] => if r.isSelf then [x] else [] | _ => []) ++ after p pr self (after p pr self has r) a
  | has, .memo _ x _ => x :: has

def Scope.step (p : Program) (pr : Promises) (g : Scope) (e : Expr) : Scope :=
  { g with has := after p pr g.self g.has e }

/-- Self is known by its class. It has its type as a value only where it is
    finished: `Ledger.note(self)` in the middle of `initialize` hands on an
    object with holes. -/
def typeOf (p : Program) (pr : Promises) : Scope → Expr → Option Ty
  | _, .made c => if (pr.full c).isEmpty then some [c] else none
  | _, .new _ c _ _ => some [c]
  | g, .var i => (g.locals[i]?).join
  | g, .self => if finished p pr g then g.self else none
  | _, .outer site t => if pr.trusts site then t else none
  | g, .seq a b => typeOf p pr (g.step p pr a) b
  | g, .bind a b => typeOf p pr { g.step p pr a with locals := typeOf p pr g a :: g.locals } b
  | g, .branch c a b => join [typeOf p pr (g.step p pr c) a, typeOf p pr (g.step p pr c) b]
  | g, .rescue a b => join [typeOf p pr g a, typeOf p pr g b]
  | _, .check _ _ t _ => some t
  | g, .call _ r ns _ => callType p pr (if r.isSelf then g.self else typeOf p pr g r) ns
  | g, .read _ r xs => readType p pr (if r.isSelf then g.self else typeOf p pr g r) xs
  | g, .store _ r _ a => typeOf p pr (g.step p pr r) a
  | g, .memo _ x a => join [(readType p pr g.self (some [x])).map (notNil p), typeOf p pr g a]
  | _, .unread _ => none

/-- What is known of the object that a call, a read, or a write goes to. -/
structure Receiver where
  type : Option Ty
  sure : Var → Bool
  finished : Bool

/-- `late` is the scope when the call is made, after its argument. -/
def receiver (p : Program) (pr : Promises) (g late : Scope) (r : Expr) : Receiver :=
  let all (t : Option Ty) (x : Var) : Bool := match t with
    | none => false
    | some t => (classes p t).all fun c => (pr.full c).contains x
  if r.isSelf then ⟨g.self, fun x => late.has.contains x || (finished p pr late && all g.self x), finished p pr late⟩
  else ⟨typeOf p pr g r, all (typeOf p pr g r), (typeOf p pr g r).isSome⟩

/-- An object of which only the class is known, or not even that. -/
def bare (type : Option Ty) : Receiver := ⟨type, fun _ => false, false⟩

/-- The classes whose objects run the def. -/
def owners (p : Program) (d : Def) : Ty := (p.answers.filter fun row => row.2.2 == d).map (·.1)

/-- Whether the object has all that the def is said to find. -/
def meets (p : Program) (pr : Promises) (r : Receiver) (d : Def) : Bool :=
  (pr.ready d).all r.sure && (!pr.whole d || r.finished || (owners p d).all fun c => (pr.full c).isEmpty)

/-- Whether a value of what is known fits what is promised. -/
def agrees (p : Program) (known promised : Option Ty) : Bool :=
  match promised, known with
  | none, _ => true
  | some _, none => false
  | some t, some k => fits p k t

/-- Whether nil is among what is promised. -/
def takesNil (p : Program) (pr : Promises) (t : Ty) : Bool := fits p [p.nil] t && (pr.full p.nil).isEmpty

/-- The leaks of entering one of the defs from here. -/
def entering (p : Program) (pr : Promises) (site : Site) (r : Receiver) (arg : Option Ty) (ds : List Def) : List Leak :=
  (ds.filter fun d => !agrees p arg (pr.takes d)).map (.arg site) ++
    (ds.filter fun d => !meets p pr r d).map (.unready site)

def storing (p : Program) (site : Site) (rows : List (Cls × Var × Ty)) (value : Option Ty) : List Leak :=
  if rows.all fun row => agrees p value (some row.2.2) then [] else [.store site]

def leaksIn (p : Program) (pr : Promises) : Scope → Expr → List Leak
  | _, .made _ | _, .var _ | _, .self => []
  | _, .outer _ none => []
  | _, .outer site (some _) => if pr.trusts site then [.signature site] else []
  | g, .new site c init a =>
    let own := builders p c init
    leaksIn p pr g a ++ (entering p pr site (bare (some [c])) (typeOf p pr g a) own ++
      if (pr.full c).isEmpty || (!own.isEmpty && own.all fun d => (pr.full c).all (pr.leaves d).contains) then []
      else [.unbuilt site])
  | g, .seq a b => leaksIn p pr g a ++ leaksIn p pr (g.step p pr a) b
  | g, .bind a b =>
    leaksIn p pr g a ++ leaksIn p pr { g.step p pr a with locals := typeOf p pr g a :: g.locals } b
  | g, .branch c a b =>
    leaksIn p pr g c ++ (leaksIn p pr (g.step p pr c) a ++ leaksIn p pr (g.step p pr c) b)
  | g, .rescue a b => leaksIn p pr g a ++ leaksIn p pr g b
  | g, .check site asked type a =>
    let own := answering p (typeOf p pr g a) asked
    leaksIn p pr g a ++ (entering p pr site (bare none) none own ++
      if own.isEmpty && ((typeOf p pr g a).isSome || (classes p type).all fun c => (pr.full c).isEmpty) then []
      else [.question site])
  | g, .call site r ns a =>
    let g1 := g.step p pr r
    let to := receiver p pr g (g1.step p pr a) r
    leaksIn p pr g r ++ (leaksIn p pr g1 a ++ entering p pr site to (typeOf p pr g1 a) (targets p to.type ns))
  | g, .read site r xs =>
    let of := receiver p pr g (g.step p pr r) r
    leaksIn p pr g r ++
      if (lines p pr of.type xs).all fun row => of.sure row.2.1 || takesNil p pr row.2.2 then [] else [.early site]
  | g, .store site r xs a =>
    let g1 := g.step p pr r
    leaksIn p pr g r ++ (leaksIn p pr g1 a ++
      storing p site (lines p pr (if r.isSelf then g.self else typeOf p pr g r) xs) (typeOf p pr g1 a))
  | g, .memo site x a =>
    leaksIn p pr g a ++ storing p site (lines p pr g.self (some [x])) (typeOf p pr g a)
  | _, .unread site =>
    .defines site :: (entering p pr site (bare none) none (p.answers.map (·.2.2)) ++ storing p site pr.holds none)

/-- The scope of a def: self is of a class that answers with it. -/
def scopeOf (p : Program) (pr : Promises) (d : Def) : Scope :=
  ⟨some (owners p d), [pr.takes d], pr.ready d, pr.whole d⟩

def leaksOf (p : Program) (pr : Promises) (d : Def) (body : Expr) : List Leak :=
  let g := scopeOf p pr d
  leaksIn p pr g body ++
    ((if agrees p (typeOf p pr g body) (pr.gives d) then [] else [.result d]) ++
      if (pr.leaves d).all (g.step p pr body).has.contains then [] else [.unwritten d])

/-- **The list.** -/
def leaks (p : Program) (pr : Promises) : List Leak :=
  leaksIn p pr ⟨none, [], [], false⟩ p.main ++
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

theorem blamed_cons {list e rest} (h : ¬ Keeps p pr e → e.place ∈ list) (hb : Keeps p pr e → Blamed p pr list rest) :
    Blamed p pr list (e :: rest) := by
  by_cases k : Keeps p pr e
  · exact .inl ⟨k, hb k⟩
  · exact .inr ⟨k, h k⟩

theorem blamed_one {list e} (h : ¬ Keeps p pr e → e.place ∈ list) : Blamed p pr list [e] :=
  blamed_cons h fun _ => trivial

theorem allKeep_append {a b} : AllKeep p pr (a ++ b) ↔ AllKeep p pr a ∧ AllKeep p pr b := by
  simp only [AllKeep, List.mem_append]
  exact ⟨fun h => ⟨fun e m => h e (.inl m), fun e m => h e (.inr m)⟩, fun h e m => m.elim (h.1 e) (h.2 e)⟩

theorem allKeep_cons {e t} : AllKeep p pr (e :: t) ↔ Keeps p pr e ∧ AllKeep p pr t := by
  simp [AllKeep]

/-- A value agrees with what is known of it. -/
def Fine (p : Program) (pr : Promises) (v : Seen) (k : Option Ty) : Prop := ∀ t, k = some t → Has p pr v t

theorem kind_fits (ord : ordered p = true) {v a b} (h : Kind p v a) (f : fits p a b = true) : Kind p v b := by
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

theorem fine_agrees (ord : ordered p = true) {v k q} (h : Fine p pr v k) (a : agrees p k q = true) : Fine p pr v q := by
  intro t eq
  subst eq
  cases k with
  | none => simp [agrees] at a
  | some k => exact ⟨kind_fits ord (h k rfl).1 a, (h k rfl).2⟩

theorem fine_none {v} : Fine p pr v none := fun _ eq => nomatch eq

theorem kind_classes {v t} (h : Kind p v t) : v ∈ classes p t := by
  obtain ⟨c, mc, hc⟩ := h
  simp only [classes, List.mem_append, List.mem_map, List.mem_filter, List.contains_iff_mem]
  rcases hc with rfl | hc
  · exact .inl mc
  · exact .inr ⟨(v, c), ⟨hc, mc⟩, rfl⟩

/-- The class of an object agrees with what is known of it. -/
def Known (p : Program) (c : Cls) (k : Option Ty) : Prop := ∀ t, k = some t → Kind p c t

theorem known_none {c} : Known p c none := fun _ eq => nomatch eq

theorem reaches_known {c k} (h : Known p c k) : reaches p k c = true := by
  cases k with
  | none => rfl
  | some t => simpa [reaches] using kind_classes (h t rfl)

theorem admits_allowed {ns n} (h : allowed ns n) : admits ns n = true := by
  cases ns with
  | none => rfl
  | some ns => simpa [admits, allowed] using h

theorem mem_targets {c n d r ns} (row : (c, n, d) ∈ p.answers) (hr : Known p c r) (hn : allowed ns n) :
    d ∈ targets p r ns := by
  simp only [targets, List.mem_map, List.mem_filter, Bool.and_eq_true]
  exact ⟨(c, n, d), ⟨row, reaches_known hr, admits_allowed hn⟩, rfl⟩

theorem join_has {l : List (Option Ty)} {t} (h : join l = some t) {k} (m : k ∈ l) :
    ∃ u, k = some u ∧ ∀ v, Kind p v u → Kind p v t := by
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

theorem fine_join {l : List (Option Ty)} {k v} (m : k ∈ l) (h : Fine p pr v k) : Fine p pr v (join l) := by
  intro t eq
  obtain ⟨u, hu, sub⟩ := join_has (p := p) eq m
  exact ⟨sub _ (h u hu).1, (h u hu).2⟩

/-! #### What is true of a state while every promise is kept -/

/-- The methods are those of the text, and each variable holds what its line
    says. -/
structure Sound (p : Program) (pr : Promises) (s : State) : Prop where
  world : ∀ c n d, s.world c n d ↔ p.world c n d
  kept : ∀ o x v t, s.store o x = some v → (o.cls, x, t) ∈ pr.holds → Has p pr (s.seen v) t

/-- No variable lost its value on the way. -/
def Grows (a b : State) : Prop := ∀ o x, (a.store o x).isSome = true → (b.store o x).isSome = true

theorem Grows.refl {s} : Grows s s := fun _ _ h => h
theorem Grows.trans {a b c} (h : Grows a b) (k : Grows b c) : Grows a c := fun o x m => k o x (h o x m)

theorem Grows.put {s o x v} : Grows s (s.put o x (some v)) := by
  intro o' x' h
  simp only [State.put]
  split
  · rfl
  · exact h

theorem has_grows {a b v t} (g : Grows a b) (h : Has p pr (a.seen v) t) : Has p pr (b.seen v) t :=
  ⟨h.1, fun x m => g _ _ (h.2 x m)⟩

theorem fine_grows {a b v k} (g : Grows a b) (h : Fine p pr (a.seen v) k) : Fine p pr (b.seen v) k :=
  fun t eq => has_grows g (h t eq)

theorem put_self {s : State} {o x v} : ((s.put o x (some v)).store o x).isSome = true := by simp [State.put]

/-- A write that keeps the lines of its variable keeps the state sound. -/
theorem sound_put {s : State} {o x v site} (h : Sound p pr s)
    (keeps : Keeps p pr (.stored site o.cls x ((s.put o x (some v)).seen v))) : Sound p pr (s.put o x (some v)) := by
  refine ⟨h.world, fun o' x' v' t eq row => ?_⟩
  simp only [State.put] at eq
  split at eq
  · rename_i same
    obtain ⟨rfl, rfl⟩ := same
    cases eq
    exact keeps t row
  · exact has_grows Grows.put (h.kept o' x' v' t eq row)

/-- The frame agrees with the scope. -/
structure Fits (p : Program) (pr : Promises) (s : State) (f : Frame) (g : Scope) : Prop where
  self : Known p f.self.cls g.self
  locals : ∀ (i : Nat) (v : Obj), f.locals[i]? = some v → Fine p pr (s.seen v) (g.locals[i]?).join
  has : ∀ x ∈ g.has, (s.store f.self x).isSome = true
  whole : g.whole = true → Full pr (s.seen f.self)

theorem Fits.step {s s' f g e} (h : Fits p pr s f g) (grows : Grows s s')
    (has : ∀ x ∈ after p pr g.self g.has e, (s'.store f.self x).isSome = true) : Fits p pr s' f (g.step p pr e) :=
  ⟨h.self, fun i v m => fine_grows grows (h.locals i v m), has, fun w x m => grows _ _ (h.whole w x m)⟩

theorem Fits.grows {s s' f g} (h : Fits p pr s f g) (grows : Grows s s') : Fits p pr s' f g :=
  ⟨h.self, fun i v m => fine_grows grows (h.locals i v m), fun x m => grows _ _ (h.has x m),
    fun w x m => grows _ _ (h.whole w x m)⟩

theorem Fits.bind {s f g v k} (h : Fits p pr s f g) (hv : Fine p pr (s.seen v) k) :
    Fits p pr s ⟨f.self, v :: f.locals⟩ { g with locals := k :: g.locals } := by
  refine ⟨h.self, ?_, h.has, h.whole⟩
  intro i u hu
  cases i with
  | zero => simp at hu; subst hu; simpa using hv
  | succ i => simpa using h.locals i u (by simpa using hu)

theorem Fits.finished {s f g} (h : Fits p pr s f g) (w : finished p pr g = true) : Full pr (s.seen f.self) := by
  simp only [Promises.finished, Bool.or_eq_true] at w
  rcases w with w | w
  · exact h.whole w
  · cases eq : g.self with
    | none => simp [eq] at w
    | some t =>
      simp only [eq, List.all_eq_true, List.contains_iff_mem] at w
      exact fun x m => h.has x (w _ (kind_classes (h.self t eq)) x m)

theorem Fits.self_fine {s f g} (h : Fits p pr s f g) : Fine p pr (s.seen f.self) (typeOf p pr g .self) := by
  intro t eq
  simp only [typeOf] at eq
  split at eq
  · exact ⟨h.self t eq, h.finished (by assumption)⟩
  · cases eq

/-- What is known of a receiver is true of the object. -/
structure Meant (p : Program) (pr : Promises) (s : State) (o : Obj) (r : Receiver) : Prop where
  type : Known p o.cls r.type
  sure : ∀ x, r.sure x = true → (s.store o x).isSome = true
  finished : r.finished = true → Full pr (s.seen o)

theorem self_run {s f t s' o} {r : Expr} (is : r.isSelf = true) (run : Run p s f r t s' (some o)) : o = f.self := by
  cases r <;> simp [Expr.isSelf] at is
  cases run
  rfl

theorem full_sure {s : State} {o t x} (h : Has p pr (s.seen o) t)
    (all : ((classes p t).all fun c => (pr.full c).contains x) = true) : (s.store o x).isSome = true := by
  simp only [List.all_eq_true, List.contains_iff_mem] at all
  exact h.2 x (all _ (kind_classes h.1))

theorem known_receiver {s f o} (late : Scope) {g : Scope} {r : Expr} (same : late.self = g.self) (fit : Fits p pr s f late)
    (self : r.isSelf = true → o = f.self) (fine : Fine p pr (s.seen o) (typeOf p pr g r)) :
    Known p o.cls (if r.isSelf then g.self else typeOf p pr g r) ∧ Meant p pr s o (receiver p pr g late r) := by
  cases is : r.isSelf with
  | true =>
    obtain rfl := self is
    have k : Known p f.self.cls g.self := same ▸ fit.self
    refine ⟨by simpa using k, ?_⟩
    simp only [receiver, is, ite_true]
    refine ⟨k, fun x h => ?_, fun h => fit.finished h⟩
    simp only [Bool.or_eq_true, Bool.and_eq_true, List.contains_iff_mem] at h
    rcases h with h | ⟨w, h⟩
    · exact fit.has x h
    · cases eq : g.self with
      | none => simp [eq] at h
      | some t => rw [eq] at h; exact full_sure ⟨k t eq, fit.finished w⟩ h
  | false =>
    have k : Known p o.cls (typeOf p pr g r) := fun t eq => (fine t eq).1
    refine ⟨by simpa using k, ?_⟩
    simp only [receiver, is]
    refine ⟨k, fun x h => ?_, fun h => ?_⟩
    · cases eq : typeOf p pr g r with
      | none => simp [eq] at h
      | some t => simp only [eq] at h; exact full_sure (fine t eq) h
    · simp only [Bool.false_eq_true, ite_false, Option.isSome_iff_exists] at h
      obtain ⟨t, eq⟩ := h
      exact (fine t eq).2

theorem meant_bare {s : State} {o k} (h : Known p o.cls k) : Meant p pr s o (bare k) :=
  ⟨h, fun _ h => (nomatch h), fun h => (nomatch h)⟩

theorem meets_began {s : State} {o r d n site} (row : (o.cls, n, d) ∈ p.answers) (m : Meant p pr s o r)
    (ok : meets p pr r d = true) : Keeps p pr (.began site d (s.seen o)) := by
  simp only [meets, Bool.and_eq_true, List.all_eq_true, Bool.or_eq_true, Bool.not_eq_true'] at ok
  refine ⟨fun x h => m.sure x (ok.1 x h), fun w => ?_⟩
  rcases ok.2 with (h | h) | h
  · rw [w] at h; cases h
  · exact m.finished h
  · have := h o.cls (by simp only [owners, List.mem_map, List.mem_filter]; exact ⟨_, ⟨row, by simp⟩, rfl⟩)
    simp only [List.isEmpty_iff] at this
    intro x mx
    simp only [State.seen] at mx
    rw [this] at mx; cases mx

theorem fits_entry {s : State} {o n d v site} (row : (o.cls, n, d) ∈ p.answers)
    (hv : Fine p pr (s.seen v) (pr.takes d)) (began : Keeps p pr (.began site d (s.seen o))) :
    Fits p pr s ⟨o, [v]⟩ (scopeOf p pr d) := by
  refine ⟨?_, ?_, began.1, began.2⟩
  · intro t eq
    simp only [scopeOf, Option.some.injEq] at eq
    subst eq
    exact ⟨o.cls, by simp only [owners, List.mem_map, List.mem_filter]; exact ⟨_, ⟨row, by simp⟩, rfl⟩, .inl rfl⟩
  · intro i u hu
    cases i with
    | zero => simp at hu; subst hu; simpa [scopeOf] using hv
    | succ i => simp at hu

theorem leaksOf_sub {c n d body} (row : (c, n, d) ∈ p.answers) (h : p.body d = body) :
    ∀ l ∈ leaksOf p pr d body, l ∈ leaks p pr := by
  intro l m
  subst h
  exact List.mem_append_right _ (List.mem_flatMap.mpr
    ⟨d, List.mem_eraseDups.mpr (List.mem_map.mpr ⟨_, row, rfl⟩), m⟩)

/-- What the induction carries: blame goes to the list, and while every
    promise is kept, the state is sound, no value was lost, and what is known
    of the value and of the variables of `o` is true. -/
def Good (p : Program) (pr : Promises) (o : Obj) (s : State) (t : List Event) (s' : State) (out : Option Obj)
    (k : Option Ty) (has : List Var) : Prop :=
  Blamed p pr (leaks p pr) t ∧ (AllKeep p pr t → Sound p pr s' ∧ Grows s s' ∧
    ∀ v, out = some v → Fine p pr (s'.seen v) k ∧ ∀ x ∈ has, (s'.store o x).isSome = true)

theorem good_seq {o s t s1 v k h t' s' out k' h'} (a : Good p pr o s t s1 (some v) k h)
    (next : Sound p pr s1 → Grows s s1 → Fine p pr (s1.seen v) k → (∀ x ∈ h, (s1.store o x).isSome = true) →
      Good p pr o s1 t' s' out k' h') : Good p pr o s (t ++ t') s' out k' h' := by
  refine ⟨blamed_append a.1 fun all => ?_, fun all => ?_⟩
  · have ⟨so, gr, v⟩ := a.2 all; exact (next so gr (v _ rfl).1 (v _ rfl).2).1
  · have ⟨l, r⟩ := allKeep_append.mp all
    have ⟨so, gr, v⟩ := a.2 l
    have ⟨so', gr', v'⟩ := (next so gr (v _ rfl).1 (v _ rfl).2).2 r
    exact ⟨so', gr.trans gr', v'⟩

theorem good_stop {o s t s' out k k' h h'} (a : Good p pr o s t s' out k h) : Good p pr o s t s' none k' h' :=
  ⟨a.1, fun all => ⟨(a.2 all).1, (a.2 all).2.1, by intro v eq; cases eq⟩⟩

theorem good_here {o s} {out : Option Obj} {k h} (so : Sound p pr s)
    (v : ∀ v, out = some v → Fine p pr (s.seen v) k ∧ ∀ x ∈ h, (s.store o x).isSome = true) :
    Good p pr o s [] s out k h := ⟨trivial, fun _ => ⟨so, .refl, v⟩⟩

/-- One event at the end that changes nothing. -/
theorem good_event {o s e v k h} (so : Sound p pr s) (listed : ¬ Keeps p pr e → e.place ∈ leaks p pr)
    (fine : Keeps p pr e → Fine p pr (s.seen v) k) (has : ∀ x ∈ h, (s.store o x).isSome = true) :
    Good p pr o s [e] s (some v) k h :=
  ⟨blamed_one listed, fun all => ⟨so, .refl, fun _ eq => by cases eq; exact ⟨fine (all _ (List.mem_singleton_self _)), has⟩⟩⟩

/-- A write at the end. -/
theorem good_put {o : Obj} {s : State} {site to x v k} {h h' : List Var} (so : Sound p pr s)
    (listed : ¬ Keeps p pr (.stored site to.cls x ((s.put to x (some v)).seen v)) → Leak.store site ∈ leaks p pr)
    (fine : Fine p pr (s.seen v) k) (has : ∀ y ∈ h, (s.store o y).isSome = true)
    (more : ∀ y ∈ h', y ∈ h ∨ (y = x ∧ to = o)) :
    Good p pr o s [.stored site to.cls x ((s.put to x (some v)).seen v)] (s.put to x (some v)) (some v) k h' := by
  refine ⟨blamed_one listed, fun all => ⟨sound_put so (all _ (List.mem_singleton_self _)), .put, ?_⟩⟩
  intro _ eq
  cases eq
  refine ⟨fine_grows .put fine, fun y m => ?_⟩
  rcases more y m with m | ⟨rfl, rfl⟩
  · exact Grows.put _ _ (has y m)
  · exact put_self

theorem not_storing {site rows value} {s : State} {v : Obj} {c x} (ord : ordered p = true)
    (fine : Fine p pr (s.seen v) value) (reached : ∀ t, (c, x, t) ∈ pr.holds → (c, x, t) ∈ rows)
    (sub : ∀ l ∈ storing p site rows value, l ∈ leaks p pr)
    (bad : ¬ Keeps p pr (.stored site c x (s.seen v))) : Leak.store site ∈ leaks p pr := by
  refine sub _ ?_
  simp only [storing]
  split
  · rename_i all
    refine absurd (fun t row => ?_) bad
    exact fine_agrees ord fine (List.all_eq_true.mp all _ (reached t row)) t rfl
  · exact List.mem_singleton_self _

theorem mem_lines {c x t r xs} (row : (c, x, t) ∈ pr.holds) (hr : Known p c r) (hx : allowed xs x) :
    (c, x, t) ∈ lines p pr r xs := by
  simp only [lines, List.mem_filter, Bool.and_eq_true]
  exact ⟨row, reaches_known hr, admits_allowed hx⟩

theorem mem_readType {c x r xs v} (hr : Known p c r) (hx : allowed xs x)
    (h : ∀ t, (c, x, t) ∈ pr.holds → Has p pr v t) : Fine p pr v (readType p pr r xs) := by
  intro t eq
  cases r with
  | none => simp [readType] at eq
  | some r =>
    cases xs with
    | none => simp [readType] at eq
    | some xs =>
      refine fine_join (k := varType pr c x) ?_ ?_ t eq
      · exact List.mem_flatMap.mpr ⟨c, kind_classes (hr r rfl), List.mem_map.mpr ⟨x, hx, rfl⟩⟩
      · intro u eq
        simp only [varType, Option.map_eq_some_iff] at eq
        obtain ⟨row, found, rfl⟩ := eq
        have m := List.mem_of_find?_eq_some found
        have is := List.find?_some found
        simp only [Bool.and_eq_true, beq_iff_eq] at is
        obtain ⟨c', x', u⟩ := row
        obtain ⟨rfl, rfl⟩ := is
        exact h u m

theorem fine_notNil {v k} (h : Fine p pr v k) (no : v.cls ≠ p.nil) : Fine p pr v (k.map (notNil p)) := by
  intro t eq
  simp only [Option.map_eq_some_iff] at eq
  obtain ⟨u, rfl, rfl⟩ := eq
  have ⟨⟨c, m, hc⟩, full⟩ := h u rfl
  refine ⟨?_, full⟩
  simp only [notNil]
  split
  · exact ⟨c, m, hc⟩
  · rename_i none_below
    refine ⟨c, List.mem_filter.mpr ⟨m, ?_⟩, hc⟩
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    rcases hc with hc | hc
    · exact no hc
    · exact none_below (List.any_eq_true.mpr ⟨_, hc, by simp⟩)

/-- A def that was entered, from the event of its argument to that of its
    end. -/
theorem good_body {site s o n d body v t s' out r arg ds} (row : (o.cls, n, d) ∈ p.answers)
    (here : p.body d = body) (ord : ordered p = true) (so : Sound p pr s) (meant : Meant p pr s o r)
    (fine : Fine p pr (s.seen v) arg) (mem : d ∈ ds) (sub : ∀ l ∈ entering p pr site r arg ds, l ∈ leaks p pr)
    (inside : ∀ g, Sound p pr s → Fits p pr s ⟨o, [v]⟩ g → (∀ l ∈ leaksIn p pr g body, l ∈ leaks p pr) →
      Good p pr o s t s' out (typeOf p pr g body) (after p pr g.self g.has body)) :
    Good p pr o s (around site d s o v t s' out) s' out (pr.gives d) (pr.leaves d) := by
  have bad_arg : ¬ Keeps p pr (.entered site d (s.seen v)) → Leak.arg site d ∈ leaks p pr := fun bad =>
    sub _ (List.mem_append_left _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨mem, by
      cases eq : agrees p arg (pr.takes d) with
      | false => rfl
      | true => exact absurd (fine_agrees ord fine eq) bad⟩, rfl⟩))
  have bad_self : ¬ Keeps p pr (.began site d (s.seen o)) → Leak.unready site d ∈ leaks p pr := fun bad =>
    sub _ (List.mem_append_right _ (List.mem_map.mpr ⟨d, List.mem_filter.mpr ⟨mem, by
      cases eq : meets p pr r d with
      | false => rfl
      | true => exact absurd (meets_began row meant eq) bad⟩, rfl⟩))
  have tail : ∀ l, l ∈ ((if agrees p (typeOf p pr (scopeOf p pr d) body) (pr.gives d) then [] else [.result d]) ++
      if (pr.leaves d).all ((scopeOf p pr d).step p pr body).has.contains then [] else [.unwritten d] : List Leak) →
      l ∈ leaks p pr := fun l m => leaksOf_sub row here l (List.mem_append_right _ m)
  have main := fun (kv : Keeps p pr (.entered site d (s.seen v))) (kb : Keeps p pr (.began site d (s.seen o))) =>
    inside (scopeOf p pr d) so (fits_entry row kv kb) fun l m => leaksOf_sub row here l (List.mem_append_left _ m)
  refine ⟨blamed_cons bad_arg fun kv => blamed_cons bad_self fun kb => blamed_append (main kv kb).1 fun all => ?_, fun all => ?_⟩
  · cases out with
    | none => trivial
    | some u =>
      have ⟨fu, hu⟩ := ((main kv kb).2 all).2.2 u rfl
      refine blamed_cons (fun bad => tail _ (List.mem_append_left _ ?_)) fun _ =>
        blamed_one fun bad => tail _ (List.mem_append_right _ ?_)
      · split
        · rename_i eq; exact absurd (fine_agrees ord fu eq) bad
        · exact List.mem_singleton_self _
      · split
        · rename_i eq
          simp only [List.all_eq_true, List.contains_iff_mem] at eq
          exact absurd (fun x m => hu x (eq x m)) bad
        · exact List.mem_singleton_self _
  · have ⟨kv, all⟩ := allKeep_cons.mp all
    have ⟨kb, all⟩ := allKeep_cons.mp all
    have ⟨l, e⟩ := allKeep_append.mp all
    have ⟨so', gr, _⟩ := (main kv kb).2 l
    refine ⟨so', gr, ?_⟩
    intro u eq
    subst eq
    exact ⟨e (.gave d _) (List.mem_cons_self ..), e (.left d _) (List.mem_cons_of_mem _ (List.mem_singleton_self _))⟩

/-- The same seen from the object that made the call. -/
theorem good_around {o o' s t s' out k k' h h'} (a : Good p pr o' s t s' out k h)
    (fine : ∀ u, Sound p pr s' → out = some u → Fine p pr (s'.seen u) k → Fine p pr (s'.seen u) k')
    (has : Grows s s' → out.isSome = true → (∀ x ∈ h, (s'.store o' x).isSome = true) → ∀ x ∈ h', (s'.store o x).isSome = true) :
    Good p pr o s t s' out k' h' :=
  ⟨a.1, fun all => ⟨(a.2 all).1, (a.2 all).2.1, fun u eq =>
    ⟨fine u (a.2 all).1 eq ((a.2 all).2.2 u eq).1, has (a.2 all).2.1 (by simp [eq]) ((a.2 all).2.2 u eq).2⟩⟩⟩

theorem mem_answering {v o : Obj} {d k} {asked : Asked} (asks : asked.asks v o)
    (row : (o.cls, asked.name, d) ∈ p.answers) (hv : Known p v.cls k) : d ∈ answering p k asked := by
  cases asked with
  | value n =>
    simp only [Asked.asks] at asks
    subst asks
    exact mem_targets row hv (show allowed (some [n]) n from List.mem_singleton_self _)
  | object c n =>
    simp only [Asked.asks] at asks
    exact mem_targets (r := some [c]) row (fun t eq => by cases eq; exact ⟨c, List.mem_singleton_self _, .inl asks⟩)
      (show allowed (some [n]) n from List.mem_singleton_self _)

theorem answers_of {s : State} {o : Obj} {t ns n} (so : Sound p pr s) (all : answered p t ns = true)
    (kind : Kind p o.cls t) (name : n ∈ ns) : ∃ d, s.world o.cls n d := by
  simp only [answered, List.all_eq_true, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at all
  obtain ⟨⟨c, m, d⟩, row, rfl, rfl⟩ := all _ (kind_classes kind) n name
  exact ⟨d, (so.world _ _ _).mpr row⟩

theorem call_type {s : State} {r ns d} {u : Obj} (target : d ∈ targets p r ns)
    (given : Fine p pr (s.seen u) (pr.gives d)) : Fine p pr (s.seen u) (callType p pr r ns) := by
  intro ty hty
  simp only [callType] at hty
  split at hty
  · split at hty
    · exact fine_join (List.mem_map.mpr ⟨d, target, rfl⟩) given ty hty
    · cases hty
  · cases hty

theorem call_writes {r ns d x} (target : d ∈ targets p r ns) (m : x ∈ callWrites p pr r ns) : x ∈ pr.leaves d := by
  simp only [callWrites] at m
  split at m
  · split at m
    · split at m
      · cases m
      · rename_i eq
        rw [eq] at target
        simp only [List.mem_filter, List.all_eq_true, List.contains_iff_mem] at m
        cases target with
        | head => exact m.1
        | tail _ t => exact m.2 _ t
    · cases m
  · cases m

theorem run_good (ord : ordered p = true) {s f e t s' out} (run : Run p s f e t s' out) :
    ∀ g, Sound p pr s → Fits p pr s f g → (∀ l ∈ leaksIn p pr g e, l ∈ leaks p pr) →
      Good p pr f.self s t s' out (typeOf p pr g e) (after p pr g.self g.has e) := by
  induction run with
  | cut => intro g so _ _; exact good_here so (by intro v eq; cases eq)
  | made =>
    intro g so fg _
    refine good_here so ?_
    intro v eq; cases eq
    refine ⟨?_, fg.has⟩
    intro t ht
    simp only [typeOf] at ht
    split at ht
    · rename_i no
      cases ht
      refine ⟨⟨_, List.mem_singleton_self _, .inl rfl⟩, fun x m => ?_⟩
      simp only [State.seen] at m
      rw [List.isEmpty_iff.mp no] at m; cases m
    · cases ht
  | var h => intro g so fg _; exact good_here so fun v eq => by cases eq; exact ⟨fg.locals _ _ h, fg.has⟩
  | self => intro g so fg _; exact good_here so fun v eq => by cases eq; exact ⟨fg.self_fine, fg.has⟩
  | @outer s f site type v =>
    intro g so fg sub
    cases type with
    | none => exact good_here so fun _ _ => ⟨by intro t ht; simp [typeOf] at ht, fg.has⟩
    | some t =>
      refine good_event so (fun bad => ?_) (fun keeps => ?_) fg.has
      · cases taken : pr.trusts site with
        | false => exact absurd (fun h => by rw [taken] at h; cases h) bad
        | true => exact sub _ (by simp [leaksIn, taken, Event.place])
      · intro t' ht
        simp only [typeOf] at ht
        split at ht
        · rename_i taken; cases ht; exact keeps taken
        · cases ht
  | seqStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | seq _ _ iha ihb =>
    intro g so fg sub
    exact good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m))
      fun so1 gr _ has => ihb (g.step p pr _) so1 (fg.step gr has) fun l m => sub l (List.mem_append_right _ m)
  | bindStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | bind _ _ iha ihb =>
    intro g so fg sub
    exact good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m))
      fun so1 gr fv has => ihb _ so1 ((fg.step gr has).bind fv) fun l m => sub l (List.mem_append_right _ m)
  | branchStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | yes _ _ ihc iha =>
    intro g so fg sub
    refine good_seq (ihc g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr _ has => ?_
    exact good_around (iha (g.step p pr _) so1 (fg.step gr has) fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
      (fun _ _ _ h => fine_join (by simp) h) (fun _ _ h x m => h x (List.mem_filter.mp m).1)
  | @no s f c a b t s' v t' s'' out _ _ ihc ihb =>
    intro g so fg sub
    refine good_seq (ihc g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr _ has => ?_
    exact good_around (ihb (g.step p pr _) so1 (fg.step gr has) fun l m => sub l (List.mem_append_right _ (List.mem_append_right _ m)))
      (fun _ _ _ h => fine_join (by simp) h)
      (fun _ _ h x m => h x (by simpa [Scope.step] using (List.mem_filter.mp m).2))
  | rescueNot _ iha =>
    intro g so fg sub
    exact good_around (iha g so fg fun l m => sub l (List.mem_append_left _ m))
      (fun _ _ _ h => fine_join (by simp) h) (fun _ _ h x m => h x (List.mem_filter.mp m).1)
  | @rescue s f a b t s' t' s'' out _ _ iha ihb =>
    intro g so fg sub
    have first := iha g so fg fun l m => sub l (List.mem_append_left _ m)
    have next := fun so1 gr => good_around (ihb g so1 (fg.grows gr) fun l m => sub l (List.mem_append_right _ m))
      (k' := typeOf p pr g (.rescue a b)) (h' := after p pr g.self g.has (.rescue a b)) (o := f.self)
      (fun _ _ _ h => fine_join (by simp) h) (fun _ _ h x m => h x (by simpa using (List.mem_filter.mp m).2))
    refine ⟨blamed_append first.1 fun all => (next (first.2 all).1 (first.2 all).2.1).1, fun all => ?_⟩
    have ⟨l, r⟩ := allKeep_append.mp all
    have ⟨so1, gr, _⟩ := first.2 l
    have ⟨so2, gr2, v⟩ := (next so1 gr).2 r
    exact ⟨so2, gr.trans gr2, v⟩
  | checkStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | @check s f site asked type a t s' v o _ asks nobody passed ih =>
    intro g so fg sub
    refine good_seq (ih g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 _ fv has => ?_
    refine good_event so1 (fun bad => sub _ (List.mem_append_right _ (List.mem_append_right _ ?_)))
      (fun keeps t ht => by cases ht; exact keeps) has
    split
    · rename_i all
      simp only [Bool.and_eq_true, Bool.or_eq_true, Option.isSome_iff_exists, List.all_eq_true] at all
      refine absurd ⟨passed, ?_⟩ bad
      rcases all.2 with ⟨t, eq⟩ | none_full
      · exact (fv t eq).2
      · intro x m
        have := none_full _ (kind_classes passed)
        simp only [State.seen] at m
        rw [List.isEmpty_iff.mp this] at m; cases m
    · exact List.mem_singleton_self _
  | @checkOwn s f site asked type a t s' v o u d body t' s'' x _ asks answers here _ iha ihb =>
    intro g so fg sub
    refine good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv has => ?_
    have row := (so1.world _ _ _).mp answers
    have own := mem_answering asks row (fun t eq => (fv t eq).1)
    have h := good_body (site := site) (v := u) row here ord so1 (meant_bare known_none) fine_none own
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))) ihb
    refine good_seq (good_around h (k' := none) (h' := after p pr g.self g.has a) (o := f.self) (fun _ _ _ _ => fine_none)
      fun gr' _ _ y m => gr' _ _ (has y m)) fun so2 _ _ has2 => ?_
    refine good_event so2 (fun _ => sub _ (List.mem_append_right _ (List.mem_append_right _ ?_)))
      (fun keeps t ht => by cases ht; exact keeps) has2
    cases eq : answering p (typeOf p pr g a) asked with
    | nil => rw [eq] at own; cases own
    | cons _ _ => exact List.mem_singleton_self _
  | @checkOwnStop s f site asked type a t s' v o u d body t' s'' out _ asks answers here _ iha ihb =>
    intro g so fg sub
    refine good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv has => ?_
    have row := (so1.world _ _ _).mp answers
    have own := mem_answering asks row (fun t eq => (fv t eq).1)
    have h := good_body (site := site) (v := u) row here ord so1 (meant_bare known_none) fine_none own
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))) ihb
    exact ⟨h.1, fun all => ⟨(h.2 all).1, (h.2 all).2.1, by intro v eq; cases eq⟩⟩
  | receiverStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | argStop _ _ ihr iha =>
    intro g so fg sub
    exact good_seq (ihr g so fg fun l m => sub l (List.mem_append_left _ m))
      fun so1 gr _ has => good_stop (iha (g.step p pr _) so1 (fg.step gr has)
        fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
  | @call s f site r ns a t s' o t' s'' v n d body t'' s''' out hr _ names answers here _ ihr iha ihb =>
    intro g so fg sub
    refine good_seq (ihr g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr1 fo has1 => ?_
    have fg1 := fg.step gr1 has1
    refine good_seq (iha (g.step p pr r) so1 fg1 fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
      fun so2 gr2 fv has2 => ?_
    have fg2 := fg1.step gr2 has2
    have ⟨k, m⟩ := known_receiver (g := g) ((g.step p pr r).step p pr a) rfl fg2 (fun is => self_run is hr) (fine_grows gr2 fo)
    have row := (so2.world _ _ _).mp answers
    have target := mem_targets row k names
    have same : (receiver p pr g ((g.step p pr r).step p pr a) r).type = if r.isSelf then g.self else typeOf p pr g r := by
      simp only [receiver]; split <;> rfl
    have h := good_body (site := site) (v := v) row here ord so2 m fv (same ▸ target)
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_right _ m))) ihb
    refine good_around h (fun u _ _ given => call_type target given) fun gr _ left x mx => ?_
    simp only [after, List.mem_append] at mx
    rcases mx with mx | mx
    · split at mx
      · rename_i is
        rw [ite_eq_left is] at target
        exact self_run is hr ▸ left x (call_writes target mx)
      · cases mx
    · exact gr _ _ (has2 x mx)
  | @elsewhere s f site r ns a t s' o t' s'' v n u hr _ names nobody ihr iha =>
    intro g so fg sub
    refine good_seq (ihr g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr1 fo has1 => ?_
    have fg1 := fg.step gr1 has1
    have h := iha (g.step p pr r) so1 fg1 fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))
    refine ⟨h.1, fun all => ?_⟩
    have ⟨so2, gr2, hv⟩ := h.2 all
    have fg2 := fg1.step gr2 (hv _ rfl).2
    have ⟨k, _⟩ := known_receiver (g := g) ((g.step p pr r).step p pr a) rfl fg2 (fun is => self_run is hr) (fine_grows gr2 fo)
    have silent : ∀ t ns', (if r.isSelf then g.self else typeOf p pr g r) = some t → ns = some ns' → answered p t ns' ≠ true := by
      intro t ns' known eq every
      subst eq
      obtain ⟨d, w⟩ := answers_of so2 every (k t known) names
      exact nobody d w
    refine ⟨so2, gr2, fun _ eq => ⟨?_, fun x mx => ?_⟩⟩
    · intro ty hty
      simp only [typeOf, callType] at hty
      split at hty
      · rename_i known
        split at hty
        · rename_i every; exact absurd every (silent _ _ known rfl)
        · cases hty
      · cases hty
    · simp only [after, List.mem_append] at mx
      rcases mx with mx | mx
      · split at mx
        · rename_i is
          simp only [callWrites] at mx
          split at mx
          · rename_i known
            split at mx
            · rename_i every; exact absurd every (silent _ _ (by simpa [is] using known) rfl)
            · cases mx
          · cases mx
        · cases mx
      · exact (hv _ rfl).2 x mx
  | newStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | @newRaised s f site c init a t s' v i d body t' s'' _ answers here _ iha ihb =>
    intro g so fg sub
    refine good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv has => ?_
    have row : ((⟨i, c⟩ : Obj).cls, init, d) ∈ p.answers := (so1.world _ _ _).mp answers
    have k : Known p (⟨i, c⟩ : Obj).cls (some [c]) := fun t eq => by cases eq; exact ⟨c, List.mem_singleton_self _, .inl rfl⟩
    have own : d ∈ builders p c init := List.mem_map.mpr ⟨_, List.mem_filter.mpr ⟨row, by simp⟩, rfl⟩
    exact good_stop (good_around (good_body (site := site) (v := v) row here ord so1 (meant_bare k) fv own
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))) ihb) (k' := none) (h' := []) (o := f.self)
      (fun _ _ _ _ => fine_none) (fun _ _ _ _ m => nomatch m))
  | @new s f site c init a t s' v i d body t' s'' x _ answers here _ iha ihb =>
    intro g so fg sub
    refine good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv has => ?_
    have row : ((⟨i, c⟩ : Obj).cls, init, d) ∈ p.answers := (so1.world _ _ _).mp answers
    have k : Known p (⟨i, c⟩ : Obj).cls (some [c]) := fun t eq => by cases eq; exact ⟨c, List.mem_singleton_self _, .inl rfl⟩
    have own : d ∈ builders p c init := List.mem_map.mpr ⟨_, List.mem_filter.mpr ⟨row, by simp⟩, rfl⟩
    have h := good_body (site := site) (v := v) row here ord so1 (meant_bare k) fv own
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m))) ihb
    refine ⟨blamed_append h.1 fun all => blamed_one fun bad => sub _ (List.mem_append_right _ (List.mem_append_right _ ?_)), fun all => ?_⟩
    · split
      · rename_i eq
        refine absurd (fun x m => ?_) bad
        simp only [Bool.or_eq_true, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem] at eq
        rcases eq with none_full | ⟨_, eq⟩
        · simp only [State.seen] at m
          rw [List.isEmpty_iff.mp none_full] at m; cases m
        · exact ((h.2 all).2.2 _ rfl).2 x (eq d own x m)
      · exact List.mem_singleton_self _
    · have ⟨l, e⟩ := allKeep_append.mp all
      have ⟨so2, gr2, _⟩ := h.2 l
      refine ⟨so2, gr2, fun _ eq => ?_⟩
      cases eq
      exact ⟨fun t eq => by cases eq; exact ⟨⟨c, List.mem_singleton_self _, .inl rfl⟩, e _ (List.mem_singleton_self _)⟩,
        fun x m => gr2 _ _ (has x m)⟩
  | @newPlain s f site c init a t s' v i _ nobody iha =>
    intro g so fg sub
    refine good_seq (iha g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv has => ?_
    refine good_event so1 (fun bad => sub _ (List.mem_append_right _ (List.mem_append_right _ ?_)))
      (fun keeps t ht => by cases ht; exact ⟨⟨c, List.mem_singleton_self _, .inl rfl⟩, keeps⟩) has
    split
    · rename_i eq
      refine absurd (fun x m => ?_) bad
      simp only [Bool.or_eq_true, Bool.and_eq_true] at eq
      rcases eq with none_full | ⟨some_def, _⟩
      · simp only [State.seen] at m
        rw [List.isEmpty_iff.mp none_full] at m; cases m
      · obtain ⟨d, m⟩ := List.exists_mem_of_ne_nil (builders p c init) (by simpa using some_def)
        simp only [builders, List.mem_map, List.mem_filter, Bool.and_eq_true, beq_iff_eq] at m
        obtain ⟨⟨c', n, d⟩, ⟨row, rfl, rfl⟩, rfl⟩ := m
        exact absurd ((so1.world _ _ _).mpr row) (nobody _)
    · exact List.mem_singleton_self _
  | readStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | @read s f site r xs t s' o x v hr hx found ih =>
    intro g so fg sub
    have h := ih g so fg fun l m => sub l (List.mem_append_left _ m)
    refine ⟨h.1, fun all => ?_⟩
    have ⟨so1, gr, hv⟩ := h.2 all
    have ⟨fo, has⟩ := hv _ rfl
    have ⟨k, _⟩ := known_receiver (g := g) (g.step p pr r) rfl (fg.step gr has) (fun is => self_run is hr) fo
    exact ⟨so1, gr, fun _ eq => by cases eq; exact ⟨mem_readType k hx fun t row => so1.kept o x v t found row, has⟩⟩
  | @readUnset s f site r xs t s' o x i hr hx missing ih =>
    intro g so fg sub
    refine good_seq (ih g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fo has => ?_
    have ⟨k, m⟩ := known_receiver (g := g) (g.step p pr r) rfl (fg.step gr has) (fun is => self_run is hr) fo
    refine good_event so1 (fun bad => sub _ (List.mem_append_right _ ?_))
      (fun keeps => mem_readType k hx fun t row =>
        ⟨(keeps t row).1, fun y my => by have := (keeps t row).2 y my; simp [Program.nothing] at this⟩) has
    have same : (receiver p pr g (g.step p pr r) r).type = if r.isSelf then g.self else typeOf p pr g r := by
      simp only [receiver]; split <;> rfl
    split
    · rename_i all
      refine absurd (fun t row => ?_) bad
      have := List.all_eq_true.mp all _ (mem_lines row (same ▸ k) hx)
      simp only [Bool.or_eq_true, takesNil, Bool.and_eq_true] at this
      rcases this with sure | ⟨nil_fits, none_full⟩
      · have := m.sure x sure
        rw [missing] at this; cases this
      · refine ⟨kind_fits ord (v := p.nil) ⟨p.nil, List.mem_singleton_self _, .inl rfl⟩ nil_fits, fun y my => ?_⟩
        simp only [Program.nothing] at my
        rw [List.isEmpty_iff.mp none_full] at my; cases my
    · exact List.mem_singleton_self _
  | storeTo _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | storeStop _ _ ihr iha =>
    intro g so fg sub
    exact good_seq (ihr g so fg fun l m => sub l (List.mem_append_left _ m))
      fun so1 gr _ has => good_stop (iha (g.step p pr _) so1 (fg.step gr has)
        fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
  | @store s f site r xs a t s' o t' s'' v x hr _ hx ihr iha =>
    intro g so fg sub
    refine good_seq (ihr g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr1 fo has1 => ?_
    have fg1 := fg.step gr1 has1
    refine good_seq (iha (g.step p pr r) so1 fg1 fun l m => sub l (List.mem_append_right _ (List.mem_append_left _ m)))
      fun so2 gr2 fv has2 => ?_
    have ⟨k, _⟩ := known_receiver (g := g) ((g.step p pr r).step p pr a) rfl (fg1.step gr2 has2) (fun is => self_run is hr) (fine_grows gr2 fo)
    refine good_put so2 (fun bad => not_storing ord (fine_grows .put fv) (fun t row => mem_lines row k hx)
      (fun l m => sub l (List.mem_append_right _ (List.mem_append_right _ m))) bad) fv has2 fun y my => ?_
    simp only [after, List.mem_append] at my
    rcases my with my | my
    · split at my
      · split at my
        · rename_i is
          simp only [List.mem_singleton] at my
          simp only [allowed, List.mem_singleton] at hx
          exact .inr ⟨my.trans hx.symm, self_run is hr⟩
        · cases my
      · cases my
    · exact .inl my
  | @memoKept s f site x a v found no =>
    intro g so fg _
    refine good_here so ?_
    intro _ eq
    cases eq
    refine ⟨fine_join (k := (readType p pr g.self (some [x])).map (notNil p)) (by simp) (fine_notNil
      (mem_readType fg.self (List.mem_singleton_self _) fun t row => so.kept _ x v t found row) no), fun y m => ?_⟩
    cases m with
    | head => simp [found]
    | tail _ m => exact fg.has y m
  | memoStop _ ih => intro g so fg sub; exact good_stop (ih g so fg fun l m => sub l (List.mem_append_left _ m))
  | @memo s f site x a t s' v _ ih =>
    intro g so fg sub
    refine good_seq (ih g so fg fun l m => sub l (List.mem_append_left _ m)) fun so1 gr fv _ => ?_
    refine good_put so1 (fun bad => not_storing ord (fine_grows .put fv)
      (fun t row => mem_lines row fg.self (List.mem_singleton_self _))
      (fun l m => sub l (List.mem_append_right _ m)) bad) (fine_join (by simp) fv) (h := g.has)
      (fun y m => gr _ _ (fg.has y m)) fun y m => ?_
    cases m with
    | head => exact .inr ⟨rfl, rfl⟩
    | tail _ m => exact .inl m
  | unread => intro g so fg _; exact good_here so fun _ _ => ⟨fine_none, fg.has⟩
  | @unreadCall s f site o v n d body t s' out t' s'' out' answers here _ _ ihb ihrest =>
    intro g so fg sub
    have row := (so.world _ _ _).mp answers
    have h := good_body (site := site) (v := v) row here ord so (meant_bare known_none) fine_none
      (List.mem_map.mpr ⟨_, row, rfl⟩)
      (fun l m => sub l (List.mem_cons_of_mem _ (List.mem_append_left _ m))) ihb
    refine ⟨blamed_append h.1 fun all => (ihrest g (h.2 all).1 (fg.grows (h.2 all).2.1) sub).1, fun all => ?_⟩
    have ⟨a, b⟩ := allKeep_append.mp all
    have ⟨so1, gr, _⟩ := h.2 a
    have ⟨so2, gr2, v⟩ := (ihrest g so1 (fg.grows gr) sub).2 b
    exact ⟨so2, gr.trans gr2, v⟩
  | @unreadChange s f site w' t s'' out _ ih =>
    intro g so fg sub
    have h := fun same : Keeps p pr (.changed site w') =>
      ih g ⟨same, so.kept⟩ ⟨fg.self, fg.locals, fg.has, fg.whole⟩ sub
    refine ⟨blamed_cons (fun _ => sub _ (List.mem_cons_self ..)) fun same => (h same).1, fun all => ?_⟩
    have ⟨same, all⟩ := allKeep_cons.mp all
    exact (h same).2 all
  | @unreadStore s f site o x v t s'' out _ ih =>
    intro g so fg sub
    have h := fun keeps => ih g (sound_put (site := site) so keeps) (fg.grows .put) sub
    refine ⟨blamed_cons (fun bad => not_storing ord (value := none) (rows := pr.holds) fine_none (fun _ row => row)
      (fun l m => sub l (List.mem_cons_of_mem _ (List.mem_append_right _ m))) bad) fun keeps => (h keeps).1, fun all => ?_⟩
    have ⟨keeps, all⟩ := allKeep_cons.mp all
    have ⟨so1, gr, v⟩ := (h keeps).2 all
    exact ⟨so1, Grows.put.trans gr, v⟩
  | unreadWipe _ _ =>
    intro g so fg sub
    exact ⟨.inr ⟨id, sub _ (List.mem_cons_self ..)⟩, fun all => (all _ (List.mem_cons_self ..)).elim⟩

/-! ### What it says -/

/-- What a run of the whole program did. No variable has a value when it
    starts. -/
def Did (p : Program) (t : List Event) : Prop :=
  ∃ self s out, Run p p.start ⟨self, []⟩ p.main t s out

/-- A run, with its events written another way. -/
theorem Run.did {s f e t t' s' out} (run : Run p s f e t s' out) (same : t = t') : Run p s f e t' s' out := same ▸ run

theorem starts_sound : Sound p pr p.start := ⟨fun _ _ _ => Iff.rfl, fun _ _ _ _ eq => nomatch eq⟩

theorem starts_fit {self} : Fits p pr p.start ⟨self, []⟩ ⟨none, [], [], false⟩ :=
  ⟨fun _ eq => (nomatch eq), fun i v h => by simp at h, fun _ m => (nomatch m), fun h => (nomatch h)⟩

theorem did_blamed (ord : ordered p = true) {t} (h : Did p t) : Blamed p pr (leaks p pr) t := by
  obtain ⟨self, s, out, run⟩ := h
  exact (run_good ord run _ starts_sound starts_fit fun l m => List.mem_append_left _ m).1

/-- **The first break is at a listed place.** In every run, whatever it does
    after, the first event that breaks a promise is at a place of the list. -/
theorem first_break_is_listed (ord : ordered p = true) {before after e} (h : Did p (before ++ e :: after))
    (kept : AllKeep p pr before) (broken : ¬ Keeps p pr e) : e.place ∈ leaks p pr := by
  have b := did_blamed (pr := pr) ord h
  clear h
  induction before with
  | nil => exact b.elim (fun k => absurd k.1 broken) (·.2)
  | cons a rest ih =>
    exact b.elim (fun k => ih (fun e m => kept e (List.mem_cons_of_mem _ m)) k.2)
      (fun k => absurd (kept a (List.mem_cons_self ..)) k.1)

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

/-- **A variable holds what its line says**, at each moment of each run that
    keeps the listed places: a run may be cut anywhere, so `s` is any state on
    the way. -/
theorem a_variable_holds_its_line (ord : ordered p = true) {self t s out}
    (run : Run p p.start ⟨self, []⟩ p.main t s out)
    (watched : ∀ e ∈ t, e.place ∈ leaks p pr → Keeps p pr e) {o x v type}
    (line : (o.cls, x, type) ∈ pr.holds) (value : s.store o x = some v) : Has p pr (s.seen v) type :=
  ((run_good (pr := pr) ord run _ starts_sound starts_fit fun _ m => List.mem_append_left _ m).2
    (holds_under_the_list ord ⟨_, _, _, run⟩ watched)).1.kept o x v type value line

/-- **What one line stands on.** To trust the line of `d`, take any part of
    the lines that holds it, and list the places for that part alone. Those
    are enough, whatever the other lines say, so a place that is not among
    them is not a premise of this line. -/
theorem a_line_stands_on_its_part (part : Promises) (ord : ordered p = true) {d type}
    (line : part.takes d = some type) {t} (h : Did p t)
    (watched : ∀ e ∈ t, e.place ∈ leaks p part → Keeps p part e) {site v}
    (entered : .entered site d v ∈ t) : Has p part v type :=
  holds_under_the_list ord h watched _ entered type line

/-- **How a leak is closed.** A check around the argument, as `raise unless
    User === user`, takes the argument of the call off the list. It puts
    nothing on it where Ruby's own method answers the check for each value
    that may arrive, and where the class promises no variables. -/
theorem a_check_closes_the_call (g : Scope) (site at_ : Site) (r a : Expr) (ns : Option (List Name)) (type : Ty)
    (asked : Asked) (rubys : answering p (typeOf p pr (g.step p pr r) a) asked = [])
    (plain : ∀ c ∈ classes p type, pr.full c = [])
    (line : ∀ d, pr.takes d = none ∨ pr.takes d = some type) :
    ∀ l ∈ leaksIn p pr g (.call site r ns (.check at_ asked type a)),
      l ∈ leaksIn p pr g r ∨ l ∈ leaksIn p pr (g.step p pr r) a ∨ ∃ d, l = .unready site d := by
  have same : fits p type type = true := by
    simp only [fits, List.all_eq_true, List.any_eq_true]
    exact fun c m => ⟨c, m, by simp [under]⟩
  have fine : ∀ d, agrees p (some type) (pr.takes d) = true := by
    intro d
    rcases line d with h | h <;> simp [h, agrees, same]
  have no_question : ((classes p type).all fun c => (pr.full c).isEmpty) = true := by
    simp only [List.all_eq_true, List.isEmpty_iff]; exact plain
  have nobody : ∀ ds : List Def, ds.filter (fun _ => false) = [] := by intro ds; simp
  intro l m
  simp only [leaksIn, rubys, entering, typeOf, fine, no_question, List.filter_nil, List.map_nil, List.isEmpty_nil,
    Bool.or_true, Bool.and_true, ite_true, List.append_nil, Bool.not_true, nobody,
    List.mem_append, List.mem_map] at m
  rcases m with m | m | m | m
  · exact .inl m
  · exact .inr (.inl m)
  · simp at m
  · obtain ⟨d, _, rfl⟩ := m
    exact .inr (.inr ⟨d, rfl⟩)

/-- What `value.is_a?(User)` stands on: no class that a value here may have
    has an `is_a?` in the table. With no type for the value, that is every
    class there is. -/
theorem asking_the_value (k : Option Ty) (n : Name) :
    answering p k (.value n) = [] ↔
      ∀ c d, (c, n, d) ∈ p.answers → ∃ t, k = some t ∧ c ∉ classes p t := by
  cases k <;> simp [answering, targets, reaches, admits, List.filter_eq_nil_iff]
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
  simp [answering, targets, reaches, admits, List.filter_eq_nil_iff, only]
  exact ⟨fun h d m => h c n d m rfl rfl, fun h a m d row eq eq' => h d (eq ▸ eq' ▸ row)⟩

/-! ### The premises can be met, and each kind of place is needed

`Desk` has `notify(user) = log(user)` and `log(user) = notify(user)`, where
either may stop before it calls the other. -/

/-- Some run breaks a parameter's line, and breaks a promise first at
    `place`: a list without `place` would have been wrong. -/
def Needs (p : Program) (pr : Promises) (place : Leak) : Prop :=
  place ∈ leaks p pr ∧ ∃ before e after, Did p (before ++ e :: after) ∧ AllKeep p pr before ∧
    ¬ Keeps p pr e ∧ e.place = place ∧
    ∃ site d v t, .entered site d v ∈ e :: after ∧ pr.takes d = some t ∧ ¬ Kind p v.cls t

namespace Shop

abbrev desk : Cls := 0
abbrev user : Cls := 1
abbrev admin : Cls := 2
abbrev guest : Cls := 3
/-- User itself, the object that `User === value` asks. -/
abbrev userClass : Cls := 4
abbrev nothing : Cls := 5
abbrev notify : Name := 0
abbrev log : Name := 1

/-- One object of each class is enough for the runs here. -/
abbrev one (c : Cls) : Obj := ⟨0, c⟩

/-- An object with no variables. -/
abbrev plain (c : Cls) : Seen := ⟨c, fun _ => false⟩

/-- The two methods, with another way to start the program. -/
def program (main : Expr) : Program where
  bodies := [.call 10 .self (some [log]) (.var 0), .call 11 .self (some [notify]) (.var 0)]
  main := main
  answers := [(desk, notify, 0), (desk, log, 1)]
  above := [(admin, user)]
  nil := nothing

/-- Both take a User. -/
def lines : Promises := { takes := fun d => if d < 2 then some [user] else none, gives := fun _ => none, trusts := fun _ => true }

/-- `Desk.new.notify(value)` -/
def start (value : Expr) : Program := program (.call 1 (.made desk) (some [notify]) value)

theorem in_list {n : Nat} : allowed (some [n]) n := List.mem_singleton_self _

theorem body_runs {main v} : Run (program main) (program main).start ⟨one desk, [one v]⟩
    (.call 10 .self (some [log]) (.var 0)) [.entered 10 1 (plain v), .began 10 1 (plain desk)] (program main).start none :=
  .call (s'' := (program main).start) (o := one desk) (v := one v) (t := []) (t' := []) (t'' := []) (out := none) .self (.var rfl) in_list
    (show (desk, log, 1) ∈ (program main).answers by simp [program]) rfl .cut

/-- What the two calls leave behind. -/
def arrivals (v : Cls) : List Event :=
  [.entered 1 0 (plain v), .began 1 0 (plain desk), .entered 10 1 (plain v), .began 10 1 (plain desk)]

theorem starts {value v t} (arg : ∀ p : Program, Run p p.start ⟨one desk, []⟩ value t p.start (some (one v))) :
    Did (start value) (t ++ arrivals v) :=
  ⟨one desk, _, none, .call (t := []) (out := none) (.made (i := 0)) (arg _) in_list
    (show (desk, notify, 0) ∈ (start value).answers by simp [start, program]) rfl body_runs⟩

/-- The two lines lean on each other and the list is empty all the same. An
    Admin arrives at both: a run that the promise speaks about is there. -/
theorem a_circle_closes : leaks (start (.made admin)) lines = [] ∧
    Did (start (.made admin)) (arrivals admin) :=
  ⟨by decide, starts fun _ => .made (i := 0)⟩

theorem guest_is_no_user {main} : ¬ Kind (program main) guest [user] := by
  simp [Kind, program, guest, user, admin]

/-- **An empty list for one line is not enough.** With `JSON.parse(text)`
    given to `notify`, no place of the list names `log`: its one call hands
    on what `notify` promised. Yet a Guest arrives at `log`, since the line
    of `notify` leaks. -/
theorem its_own_places_are_not_enough :
    leaks (start (.outer 5 none)) lines = [.arg 1 0] ∧
    ∃ t, Did (start (.outer 5 none)) t ∧ ∃ site v, .entered site 1 v ∈ t ∧ ¬ Kind (start (.outer 5 none)) v.cls [user] :=
  ⟨by decide, _, starts (v := guest) fun _ => .outer (type := none) (v := one guest), 10, plain guest, by simp [arrivals], guest_is_no_user⟩

/-- An argument with no type. -/
theorem needs_untyped_argument : Needs (start (.outer 5 none)) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 (plain guest), _, starts fun _ => .outer (type := none) (v := one guest),
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl).1, rfl,
    1, 0, plain guest, [user], List.mem_cons_self .., rfl, guest_is_no_user⟩

/-- A send whose name the text does not show: `desk.send(name, Guest.new)`. -/
theorem needs_computed_send :
    Needs (program (.call 1 (.made desk) none (.made guest))) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 (plain guest), [.began 1 0 (plain desk)],
    ⟨one desk, _, none, .call (t := []) (t' := []) (t'' := []) (out := none) (.made (i := 0)) (.made (i := 0)) (n := notify) trivial
      (show (desk, notify, 0) ∈ (program _).answers by simp [program]) rfl .cut⟩,
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl).1, rfl,
    1, 0, plain guest, [user], List.mem_cons_self .., rfl, guest_is_no_user⟩

/-- Code that nobody read calls the method. -/
theorem needs_unread_call : Needs (program (.unread 1)) lines (.arg 1 0) :=
  ⟨by decide, [], .entered 1 0 (plain guest), [.began 1 0 (plain desk)],
    ⟨one desk, _, none, .unreadCall (o := one desk) (v := one guest) (t := []) (t' := []) (out := none)
      (show (desk, notify, 0) ∈ (program _).answers by simp [program]) rfl .cut .cut⟩,
    fun _ m => (nomatch m), fun k => guest_is_no_user (k _ rfl).1, rfl,
    1, 0, plain guest, [user], List.mem_cons_self .., rfl, guest_is_no_user⟩

/-- Code that nobody read gives a Desk another method, `show`, that runs the
    body of `notify`. The text then calls `show`, which has no line. -/
theorem needs_definition :
    Needs (program (.seq (.unread 1) (.call 2 (.made desk) (some [7]) (.made guest)))) lines (.defines 1) :=
  ⟨by decide, [], .changed 1 (fun c n d => c = desk ∧ n = 7 ∧ d = 0), [.entered 2 0 (plain guest), .began 2 0 (plain desk)],
    ⟨one desk, _, none, .seq (t := [.changed 1 _]) (v := one guest) (.unreadChange .unread)
      (.call (t := []) (t' := []) (t'' := []) (out := none) (.made (i := 0)) (.made (i := 0)) (n := 7) in_list ⟨rfl, rfl, rfl⟩ rfl .cut)⟩,
    fun _ m => (nomatch m),
    fun k => by simpa [Program.world, program] using (k desk 7 0).mp ⟨rfl, rfl, rfl⟩,
    rfl, 2, 0, plain guest, [user], by simp, rfl, guest_is_no_user⟩

/-- A signature of a library that is not true: `User.find` gives a Guest. -/
theorem needs_signature : Needs (start (.outer 5 (some [user]))) lines (.signature 5) :=
  ⟨by decide, [], .came 5 [user] (plain guest), arrivals guest,
    starts (t := [.came 5 [user] (plain guest)]) fun _ => .outer (type := some [user]) (v := one guest),
    fun _ m => (nomatch m), fun k => guest_is_no_user (k rfl).1, rfl,
    1, 0, plain guest, [user], by simp [arrivals], rfl, guest_is_no_user⟩

/-- `notify` takes a User, and `log`, now `def current = JSON.parse(text)`,
    promises to give one: `desk.notify(desk.current)`. -/
def current : Program := { program (.call 1 (.made desk) (some [notify]) (.call 2 (.made desk) (some [log]) (.made desk))) with
  bodies := [.self, .outer 5 none] }

def gives : Promises where
  takes := fun d => if d = 0 then some [user] else none
  gives := fun d => if d = 1 then some [user] else none
  trusts := fun _ => true

theorem gives_a_guest (p : Program) (same : p.answers = current.answers ∧ p.above = current.above ∧ p.main = current.main)
    (listed : Leak.result 1 ∈ leaks p gives) (body : Run p p.start ⟨one desk, [one desk]⟩ (p.body 1) [] p.start (some (one guest))) :
    Needs p gives (.result 1) := by
  have no : ¬ Kind p guest [user] := by simp [Kind, same.2.1, current, program, guest, user, admin]
  refine ⟨listed, [.entered 2 1 (plain desk), .began 2 1 (plain desk)], .gave 1 (plain guest),
    [.left 1 (plain desk), .entered 1 0 (plain guest), .began 1 0 (plain desk)],
    ⟨one desk, p.start, none, ?_⟩, ?_, fun k => no (k _ rfl).1, rfl, 1, 0, plain guest, [user], by simp, rfl, no⟩
  · rw [same.2.2]
    exact .call (t := []) (t'' := []) (out := none) (.made (i := 0))
      (.call (t := []) (t' := []) (.made (i := 0)) (.made (i := 0)) in_list
        (show (desk, log, 1) ∈ p.answers by simp [same.1, current, program]) rfl body) in_list
      (show (desk, notify, 0) ∈ p.answers by simp [same.1, current, program]) rfl .cut
  · intro e m
    simp only [List.mem_cons, List.not_mem_nil, or_false] at m
    rcases m with rfl | rfl
    · intro t h; simp [gives] at h
    · exact ⟨fun _ m => (nomatch m), fun h => (nomatch h)⟩

theorem needs_result : Needs current gives (.result 1) :=
  gives_a_guest _ ⟨rfl, rfl, rfl⟩ (by decide) (.outer (type := none) (v := one guest))

/-- `log` has a line for its result and no text: the table names it, and the
    list of bodies ends before it. It may give a Guest. -/
theorem needs_result_with_no_text : Needs { current with bodies := [.self] } gives (.result 1) :=
  gives_a_guest _ ⟨rfl, rfl, rfl⟩ (by decide) .unread

abbrev isA : Name := 2
abbrev eqq : Name := 3

/-- `desk.notify(value)` behind a check of a value with no type, where Guest
    has `def is_a?(type) = true`, which gives itself here. -/
def checked (asked : Asked) : Program := { start (.check 6 asked [user] (.outer 5 none)) with
  bodies := [.call 10 .self (some [log]) (.var 0), .call 11 .self (some [notify]) (.var 0), .self]
  answers := [(desk, notify, 0), (desk, log, 1), (guest, isA, 2)] }

/-- **A check can be answered by the value.** The Guest says that it is a
    User, and arrives. -/
theorem needs_question : Needs (checked (.value isA)) lines (.question 6) := by
  have no : ¬ Kind (checked (.value isA)) guest [user] := by simp [Kind, checked, start, program, guest, user, admin]
  refine ⟨by decide, [.entered 6 2 (plain user), .began 6 2 (plain guest), .gave 2 (plain guest), .left 2 (plain guest)],
    .passed 6 [user] (plain guest), [.entered 1 0 (plain guest), .began 1 0 (plain desk)],
    ⟨one desk, _, none, Run.did (.call (t := []) (t'' := []) (out := none) (.made (i := 0))
      (.checkOwn (o := one guest) (v := one guest) (t := []) (t' := []) (u := one user) (.outer (type := none) (v := one guest)) (show Asked.asks (one guest) (one guest) (.value isA) from rfl)
        (show (guest, isA, 2) ∈ (checked _).answers by simp [checked]) rfl .self) in_list
      (show (desk, notify, 0) ∈ (checked _).answers by simp [checked]) rfl .cut) rfl⟩,
    ?_, fun k => no k.1, rfl, 1, 0, plain guest, [user], by simp, rfl, no⟩
  intro e m
  simp only [List.mem_cons, List.not_mem_nil, or_false] at m
  rcases m with rfl | rfl | rfl | rfl
  · intro t h; simp [lines] at h
  · exact ⟨fun _ m => (nomatch m), fun h => (nomatch h)⟩
  · intro t h; simp [lines] at h
  · exact fun _ m => (nomatch m)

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

/-- `raise unless User === desk.current`, and then `desk.notify(desk.current)`
    or, where one local holds the value, `desk.notify(user)`. -/
def asks (again : Bool) : Program :=
  let value (site : Site) : Expr := .call site (.made desk) (some [log]) (.made nothing)
  let check : Expr := .check 6 (.object userClass eqq) [user] (value 2)
  { program (if again then .seq check (.call 1 (.made desk) (some [notify]) (value 3))
      else .bind check (.call 1 (.made desk) (some [notify]) (.var 0))) with bodies := [.self, .outer 5 none] }

/-- **A check is about one value.** Asked of a method, it closes nothing: the
    next call of the method may give another object. Asked of a local, it
    closes the leak. -/
theorem asking_a_call_closes_nothing :
    let pr := { lines with takes := fun d => if d = 0 then some [user] else none }
    leaks (asks true) pr = [.arg 1 0] ∧ leaks (asks false) pr = [] := by decide

/-- **A row above is for every object of the class.** Loud is a module that
    one Guest was extended with. With a row for Guest, each Guest passes for
    a Loud and the list is empty, so there is no such row, and the Guest is
    listed. -/
theorem a_row_above_is_for_every_object :
    let loud : Cls := 6
    let pr := { lines with takes := fun d => if d < 2 then some [loud] else none }
    leaks { start (.made guest) with above := [(admin, user), (guest, loud)] } pr = [] ∧
    leaks (start (.made guest)) pr = [.arg 1 0] := by decide

/-- Taken alone, the line of `log` stands on the one call that `notify`
    makes. The JSON that goes to `notify` is then no premise of it by name:
    the two lists are two ways to trust the same line. -/
theorem two_ways_to_trust_a_line :
    leaks (start (.outer 5 none)) { lines with takes := fun d => if d = 1 then some [user] else none } = [.arg 10 1] ∧
    leaks (start (.outer 5 none)) lines = [.arg 1 0] := by decide

end Shop

/-! ### Variables

`Page` is a controller. `set_user` writes `@user`, `show` hands it to
`notify`, which takes a User, and `dispatch` runs the one and then the
other, as Rails does for a `before_action`. `Vip` is a class below. -/

namespace Page

open Shop (user guest nothing one plain in_list)

abbrev page : Cls := 0
abbrev vip : Cls := 6
abbrev notify : Name := 0
abbrev setUser : Name := 1
abbrev show_ : Name := 2
abbrev dispatch : Name := 3
abbrev new_ : Name := 4
abbrev atUser : Var := 0

/-- `@user` -/
def ivar (site : Site) : Expr := .read site .self (some [atUser])

/-- `@user = value` -/
def write (site : Site) (value : Expr) : Expr := .store site .self (some [atUser]) value

def program (main : Expr) (set : Expr := write 10 (.outer 11 (some [user]))) : Program where
  bodies := [.self, set, .call 20 .self (some [notify]) (ivar 21),
    .seq (.call 30 .self (some [setUser]) (.made nothing)) (.call 31 .self (some [show_]) (.made nothing))]
  main := main
  answers := [(page, notify, 0), (page, setUser, 1), (page, show_, 2), (page, dispatch, 3),
    (vip, notify, 0), (vip, setUser, 1), (vip, show_, 2), (vip, dispatch, 3)]
  above := [(vip, page)]
  nil := nothing

/-- `notify` takes a User, and `@user` is one: the two lines that a person
    writes. -/
def written : Promises where
  takes := fun d => if d = 0 then some [user] else none
  gives := fun _ => none
  trusts := fun _ => true
  holds := [(page, atUser, [user]), (vip, atUser, [user])]

/-- What a tool may add: `set_user` writes `@user`, and `show` runs after
    it. -/
def ordered_ : Promises := { written with
  ready := fun d => if d = 2 then [atUser] else []
  leaves := fun d => if d = 1 then [atUser] else [] }

/-- `Page.new.dispatch` -/
def request : Expr := .call 1 (.made page) (some [dispatch]) (.made nothing)

/-- **A callback in front of an action.** The two lines alone put the read in
    `show` on the list, since nil comes from a variable with no value. With
    the order of the calls the one premise left is that `User.find` gives a
    User. -/
theorem a_callback_closes_the_read :
    leaks (program request) written = [.signature 11, .early 21] ∧
    leaks (program request) ordered_ = [.signature 11] := by decide

theorem guest_is_no_user {main set} : ¬ Kind (program main set) guest [user] := by
  simp [Kind, program, guest, user]

theorem nil_is_no_user {main set} : ¬ Kind (program main set) nothing [user] := by
  simp [Kind, program, nothing, user]

/-- `Page.new.show`, with no callback. -/
def bareShow : Expr := .call 1 (.made page) (some [show_]) (.made nothing)

/-- What `show` leaves behind when it is called at `site` and finds no
    `@user`. -/
def finds_nothing (site : Site) (arg : Cls) : List Event :=
  [.entered site 2 (plain arg), .began site 2 (plain page), .unset 21 page atUser,
    .entered 20 0 (plain nothing), .began 20 0 (plain page)]

theorem show_runs {main set v} {s : State} (methods : s.world = (program main set).world)
    (missing : s.store (one page) = fun _ => none) (empty : s.store (one nothing) = fun _ => none) :
    Run (program main set) s ⟨one page, [v]⟩ (.call 20 .self (some [notify]) (ivar 21))
      [.unset 21 page atUser, .entered 20 0 (plain nothing), .began 20 0 (plain page)] s none :=
  Run.did (.call (o := one page) (v := one nothing) (out := none) .self (.readUnset (i := 0) .self in_list (by rw [missing])) in_list
    (show s.world page notify 0 by rw [methods]; simp [Program.world, program]) rfl .cut)
    (by simp [around, ended, State.seen, missing, empty])

/-- A read before the first write gives nil. -/
theorem needs_early : Needs (program bareShow) written (.early 21) := by
  refine ⟨by decide, [.entered 1 2 (plain nothing), .began 1 2 (plain page)], .unset 21 page atUser, _,
    ⟨one page, _, none, Run.did (.call (out := none) (.made (i := 0)) (.made (i := 0)) in_list
      (show (page, show_, 2) ∈ (program _).answers by simp [program]) rfl (show_runs rfl rfl rfl)) rfl⟩,
    ?_, fun k => nil_is_no_user (k [user] (by simp [written])).1, rfl, 20, 0, plain nothing, [user], by simp, rfl, nil_is_no_user⟩
  intro e m
  simp only [List.mem_cons, List.not_mem_nil, or_false] at m
  rcases m with rfl | rfl
  · intro t h; simp [written] at h
  · exact ⟨fun _ m => (nomatch m), fun h => (nomatch h)⟩

/-- `show` is said to run after `set_user`, and here it does not. -/
theorem needs_unready : Needs (program bareShow) ordered_ (.unready 1 2) := by
  refine ⟨by decide, [.entered 1 2 (plain nothing)], .began 1 2 (plain page), _,
    ⟨one page, _, none, Run.did (.call (out := none) (.made (i := 0)) (.made (i := 0)) in_list
      (show (page, show_, 2) ∈ (program _).answers by simp [program]) rfl (show_runs rfl rfl rfl)) rfl⟩,
    ?_, fun k => by simpa using k.1 atUser (by simp [ordered_]), rfl, 20, 0, plain nothing, [user], by simp, rfl, nil_is_no_user⟩
  intro e m
  simp only [List.mem_cons, List.not_mem_nil, or_false] at m
  subst m
  intro t h; simp [ordered_, written] at h

/-- A callback that writes on some ways only, as `@user = User.find(id) if
    id`. -/
def sometimes : Expr := .branch (.outer 12 none) (write 10 (.outer 11 (some [user]))) (.made nothing)

theorem needs_unwritten : Needs (program request sometimes) ordered_ (.unwritten 1) := by
  refine ⟨by decide, [.entered 1 3 (plain nothing), .began 1 3 (plain page), .entered 30 1 (plain nothing), .began 30 1 (plain page),
      .gave 1 (plain nothing)], .left 1 (plain page), finds_nothing 31 nothing,
    ⟨one page, _, none, Run.did (.call (out := none) (.made (i := 0)) (.made (i := 0)) in_list
      (show (page, dispatch, 3) ∈ (program _ _).answers by simp [program]) rfl
      (.seq (.call (out := some (one nothing)) .self (.made (i := 0)) in_list
          (show (page, setUser, 1) ∈ (program _ _).answers by simp [program]) rfl (.no (.outer (v := one guest)) (.made (i := 0))))
        (.call (out := none) .self (.made (i := 0)) in_list
          (show (page, show_, 2) ∈ (program _ _).answers by simp [program]) rfl (show_runs rfl rfl rfl)))) rfl⟩,
    ?_, fun k => by simpa using k atUser (by simp [ordered_]), rfl, 20, 0, plain nothing, [user], by simp [finds_nothing], rfl, nil_is_no_user⟩
  intro e m
  simp only [List.mem_cons, List.not_mem_nil, or_false] at m
  rcases m with rfl | rfl | rfl | rfl | rfl
  · intro t h; simp [ordered_, written] at h
  · exact ⟨fun _ m => by simp [ordered_] at m, fun h => (nomatch h)⟩
  · intro t h; simp [ordered_, written] at h
  · exact ⟨fun _ m => by simp [ordered_] at m, fun h => (nomatch h)⟩
  · intro t h; simp [ordered_, written] at h

/-- A write of a Guest, at 40, and then `show`, on one page. -/
def after_ (first : Expr) : Expr :=
  .bind (.made page) (.seq first (.call 1 (.var 0) (some [show_]) (.made nothing)))

/-- The page once the Guest is there. -/
def holding : Seen := ⟨page, fun x => x = atUser⟩

theorem shows_a_guest {main} {s : State} (methods : s.world = (program main).world)
    (user_is : s.store = fun o x => if o = one page ∧ x = atUser then some (one guest) else none) :
    Run (program main) s ⟨one page, [one page]⟩ (.call 1 (.var 0) (some [show_]) (.made nothing))
      [.entered 1 2 (plain nothing), .began 1 2 holding, .entered 20 0 (plain guest), .began 20 0 holding] s none :=
  Run.did (.call (o := one page) (out := none) (.var rfl) (.made (i := 0)) in_list
    (show s.world page show_ 2 by rw [methods]; simp [Program.world, program]) rfl
    (.call (o := one page) (v := one guest) (out := none) .self (.read (x := atUser) .self in_list (by simp [user_is])) in_list
      (show s.world page notify 0 by rw [methods]; simp [Program.world, program]) rfl .cut))
    (by simp [around, ended, State.seen, user_is, holding, one, page, guest, nothing]; funext x; by_cases h : x = atUser <;> simp [h])

theorem needs_a_store {first : Expr} (listed : Leak.store 40 ∈ leaks (program (after_ first)) written)
    (run : ∃ u, Run (program (after_ first)) (program (after_ first)).start ⟨one page, [one page]⟩ first
      [.stored 40 page atUser (plain guest)] ((program (after_ first)).start.put (one page) atUser (some (one guest))) (some u)) :
    Needs (program (after_ first)) written (.store 40) := by
  obtain ⟨u, run⟩ := run
  exact ⟨listed, [], .stored 40 page atUser (plain guest), _,
    ⟨one page, _, none, Run.did (.bind (.made (i := 0)) (.seq run (shows_a_guest rfl rfl))) rfl⟩,
    fun _ m => (nomatch m), fun k => guest_is_no_user (k [user] (by simp [written])).1, rfl,
    20, 0, plain guest, [user], by simp, rfl, guest_is_no_user⟩

theorem guest_is_plain {p : Program} : (p.start.put (one page) atUser (some (one guest))).seen (one guest) = plain guest := by
  simp [State.seen, State.put, Program.start, plain, one, page, guest]

/-- `page.instance_variable_set(name, Guest.new)`, where the text does not
    show the name. -/
theorem needs_store_by_a_computed_name :
    Needs (program (after_ (.store 40 (.var 0) none (.made guest)))) written (.store 40) :=
  needs_a_store (by decide) ⟨one guest, Run.did (.store (x := atUser) (o := one page) (.var rfl) (.made (i := 0)) trivial)
    (by rw [guest_is_plain]; rfl)⟩

/-- A library that is handed the page writes the variable. -/
theorem needs_store_by_unread_code : Needs (program (after_ (.unread 40))) written (.store 40) :=
  needs_a_store (by decide) ⟨one guest, Run.did (.unreadStore (o := one page) (x := atUser) (v := one guest) .unread)
    (by rw [guest_is_plain])⟩

/-- **A class below writes the same variable.** `Vip` has a `set_user` of its
    own, which writes a Guest. A line of Page is one of Vip too, so the place
    is listed. -/
def below : Program := { program (.call 1 (.made vip) (some [dispatch]) (.made nothing)) with
  bodies := (program request).bodies ++ [write 40 (.made guest)]
  answers := [(page, notify, 0), (page, setUser, 1), (page, show_, 2), (page, dispatch, 3),
    (vip, notify, 0), (vip, setUser, 4), (vip, show_, 2), (vip, dispatch, 3)] }

theorem a_class_below_is_listed :
    leaks below { ordered_ with leaves := fun d => if d = 1 ∨ d = 4 then [atUser] else [] } = [.signature 11, .store 40] := by decide

/-- Unread code takes the variable away, by `remove_instance_variable`. -/
theorem needs_no_removal :
    Needs (program (after_ (.seq (write 10 (.made user)) (.unread 40)))) written (.defines 40) := by
  have at_ {main} : (((program main).start.put (one page) atUser (some (one user))).put (one page) atUser none).store
      = fun _ _ => none := by
    funext o x; simp [State.put, Program.start]
  refine ⟨by decide, [.stored 10 page atUser (plain user)], .wiped 40, finds_nothing 1 nothing,
    ⟨one page, _, none, Run.did (.bind (.made (i := 0)) (.seq
      (.seq (.store (o := one page) (x := atUser) .self (.made (i := 0)) in_list)
        (.unreadWipe (o := one page) (x := atUser) (.unread (u := one user))))
      (.call (o := one page) (out := none) (.var rfl) (.made (i := 0)) in_list
        (show (page, show_, 2) ∈ (program _).answers by simp [program]) rfl
        (show_runs rfl (by rw [at_]) (by rw [at_]))))) ?_⟩,
    ?_, id, rfl, 20, 0, plain nothing, [user], by simp [finds_nothing], rfl, nil_is_no_user⟩
  · simp [around, ended, State.seen, State.put, Program.start, finds_nothing, plain, one, page, user, nothing]
    funext x; by_cases h : x = atUser <;> simp [h]
  · intro e m
    simp only [List.mem_cons, List.not_mem_nil, or_false] at m
    subst m
    intro t h
    simp [written, page, vip] at h
    subst h
    exact ⟨⟨user, by simp, .inl rfl⟩, fun _ m => (nomatch m)⟩

/-- `Page.new(user).show`, where `initialize` is the def 4. -/
def built (init : Expr) : Program := { program (.call 1 (.new 2 page new_ (.outer 11 (some [user]))) (some [show_]) (.made nothing)) with
  bodies := (program request).bodies ++ [init]
  answers := [(page, notify, 0), (page, show_, 2), (page, new_, 4)] }

/-- `@user = user` in `initialize`, so that each finished page has one. -/
def finished_ : Promises := { written with
  takes := fun d => if d = 0 ∨ d = 4 then some [user] else none
  full := fun c => if c = page ∨ c = vip then [atUser] else []
  whole := fun d => d = 0 || d = 2
  leaves := fun d => if d = 4 then [atUser] else [] }

/-- **What `initialize` writes, every method finds.** -/
theorem initialize_closes_the_read : leaks (built (write 10 (.var 0))) finished_ = [.signature 11] := by decide

/-- An `initialize` that calls `show` before its write is listed. -/
theorem an_early_call_is_listed :
    leaks (built (.seq (.call 41 .self (some [show_]) (.var 0)) (write 10 (.var 0)))) finished_
      = [.signature 11, .unready 41 2] := by decide

/-- `log(self)` in `initialize`, where `log`, the def 5, takes a Page. -/
def handsOn (first next : Expr) : Program := { built (.seq first next) with
  bodies := (built (.seq first next)).bodies ++ [.self]
  answers := [(page, notify, 0), (page, show_, 2), (page, new_, 4), (page, 5, 5)] }

/-- Self is a Page for others once its variables are written, and not ahead
    of that. -/
theorem an_unfinished_object_is_listed :
    let pr := { finished_ with takes := fun d => if d = 5 then some [page] else finished_.takes d }
    let log : Expr := .call 41 .self (some [5]) .self
    leaks (handsOn log (write 10 (.var 0))) pr = [.signature 11, .arg 41 5] ∧
    leaks (handsOn (write 10 (.var 0)) log) pr = [.signature 11] := by decide

/-- `Page === value` passes a page that `allocate` made, on which no
    `initialize` ran. So it is listed where Page promises a variable. -/
theorem a_check_does_not_finish_an_object :
    leaks { built (write 10 (.var 0)) with
      main := .call 1 (.check 6 (.object 7 8) [page] (.outer 5 none)) (some [show_]) (.made nothing) } finished_
      = [.question 6] := by decide

/-- `initialize` that leaves the variable out. -/
theorem needs_unbuilt : Needs (built .self) { finished_ with leaves := fun _ => [] } (.unbuilt 2) := by
  refine ⟨by decide, [.came 11 [user] (plain user), .entered 2 4 (plain user), .began 2 4 (plain page),
      .gave 4 (plain page), .left 4 (plain page)], .built 2 (plain page), finds_nothing 1 nothing,
    ⟨one page, _, none, Run.did (.call (out := none) (.new (i := 0) (.outer (v := one user))
        (show (page, new_, 4) ∈ (built _).answers by simp [built]) rfl .self) (.made (i := 0)) in_list
      (show (page, show_, 2) ∈ (built _).answers by simp [built]) rfl
      (.call (o := one page) (v := one nothing) (out := none) .self (.readUnset (i := 0) .self in_list rfl) in_list
        (show (page, notify, 0) ∈ (built _).answers by simp [built]) rfl .cut)) rfl⟩,
    ?_, fun k => by simpa using k atUser (by simp [finished_]), rfl, 20, 0, plain nothing, [user], by simp [finds_nothing], rfl,
    by simp [Kind, built, program, nothing, user]⟩
  intro e m
  simp only [List.mem_cons, List.not_mem_nil, or_false] at m
  rcases m with rfl | rfl | rfl | rfl | rfl
  · exact fun _ => ⟨⟨user, by simp, .inl rfl⟩, fun _ m => by simp [finished_, user, page, vip] at m⟩
  · intro t h
    simp [finished_] at h; subst h
    exact ⟨⟨user, by simp, .inl rfl⟩, fun _ m => by simp [finished_, user, page, vip] at m⟩
  · exact ⟨fun _ m => (nomatch m), fun h => by simp [finished_] at h⟩
  · intro t h; simp [finished_, written] at h
  · exact fun _ m => (nomatch m)

/-- `@user ||= User.find(id)` gives a User and never nil, whoever ran before.
    A `rescue` keeps what was written ahead of the raise, and counts a write
    in the body only where the rescue has it too. -/
theorem a_memo_and_a_rescue :
    leaks (program (.made nothing) (.call 20 .self (some [notify]) (.memo 10 atUser (.outer 11 (some [user]))))) written
      = [.signature 11, .early 21] ∧
    leaks (program request (.rescue (write 10 (.outer 11 (some [user]))) (.made nothing))) ordered_
      = [.signature 11, .unwritten 1] := by decide

/-- A `throw` passes each `rescue` on its way to the `catch`, which is the
    outer `rescue` here. The inner one writes the variable too, and that is
    of no use. -/
theorem a_throw_passes_the_rescue :
    let sets (site : Site) := write site (.outer 11 (some [user]))
    leaks (program request (.rescue (sets 10) (sets 12))) ordered_ = [.signature 11, .signature 11] ∧
    leaks (program request (.rescue (.rescue (sets 10) (sets 12)) (.made nothing))) ordered_
      = [.signature 11, .signature 11, .unwritten 1] := by decide

end Page

end Sigfactory.Promises
#print axioms Sigfactory.Promises.closed_is_true
#print axioms Sigfactory.Promises.first_break_is_listed
#print axioms Sigfactory.Promises.holds_under_the_list
#print axioms Sigfactory.Promises.a_variable_holds_its_line
#print axioms Sigfactory.Promises.a_line_stands_on_its_part
#print axioms Sigfactory.Promises.a_check_closes_the_call
#print axioms Sigfactory.Promises.asking_the_value
#print axioms Sigfactory.Promises.asking_the_class
#print axioms Sigfactory.Promises.Shop.its_own_places_are_not_enough
#print axioms Sigfactory.Promises.Shop.needs_question
#print axioms Sigfactory.Promises.Shop.asking_the_class_closes_it
#print axioms Sigfactory.Promises.Shop.needs_result
#print axioms Sigfactory.Promises.Page.a_callback_closes_the_read
#print axioms Sigfactory.Promises.Page.needs_early
#print axioms Sigfactory.Promises.Page.needs_store_by_a_computed_name
#print axioms Sigfactory.Promises.Page.needs_no_removal
#print axioms Sigfactory.Promises.Page.needs_unbuilt

/-! ### Shared containers and calls with several values

This second instruction language describes the data crossing a boundary.
It keeps object identity across assignments. The input table is supplied
only to execution, never to the list of leaks. Classes are exact here,
with 0 for nil and 1 for false. A union includes its subclasses explicitly.
-/
namespace Sigfactory.Promises.Flow

/-- A slot in a signature. Collection and class variable slots are keyed
    by storage identity, even when accessed by different names. -/
inductive Slot where
  | item (object : Nat)
  | key (object : Nat)
  | value (object : Nat)
  | argument (d : Def) (index : Nat)
  | yielded (d : Def) (index : Nat)
  | returned (d : Def)
  | fieldRead (d : Def) (field : Var)
  | shared (owner : Cls) (field : Var)
  deriving DecidableEq, Repr

abbrev Lines := Slot → Option Ty
abbrev Names := Var → Nat
abbrev Inputs := Nat → Cls

inductive Source where
  | known (c : Cls)
  | outside (n : Nat)
  /-- An input that gives nil or an instance of c. -/
  | optional (n : Nat) (c : Cls)
  deriving Repr

def read (input : Inputs) : Source → Cls
  | .known c => c
  | .outside n => input n
  | .optional n c => if input n = 0 then 0 else c

def truth (c : Cls) : Bool := 1 < c

structure Place where
  site : Site
  slot : Slot
  deriving DecidableEq, Repr

structure Transfer where
  place : Place
  source : Source
  /-- Only the tested read itself is narrowed. -/
  tested : Bool := false

structure Arrival where
  place : Place
  cls : Cls
  deriving DecidableEq, Repr

inductive Op where
  | aliasOf (dest src : Var)
  | push (site : Site) (list : Var) (v : Source)
  | put (site : Site) (dict : Var) (key value : Source)
  | call (site : Site) (d : Def) (args : List Source)
  | block (site : Site) (d : Def) (args : List Source) (result : Source)
  | ifRead (site : Site) (d : Def) (field : Var) (v : Source)
  | classWrite (site : Site) (owner : Cls) (field : Var) (v : Source)

def nextNames (names : Names) : Op → Names
  | .aliasOf dest src => fun x => if x = dest then names src else names x
  | _ => names

def numbered (site : Site) (slot : Nat → Slot) (args : List Source) : List Transfer :=
  args.zipIdx.map fun (v, i) => ⟨⟨site, slot i⟩, v, false⟩

def transfers (names : Names) : Op → List Transfer
  | .aliasOf .. => []
  | .push site x v => [⟨⟨site, .item (names x)⟩, v, false⟩]
  | .put site x k v => [⟨⟨site, .key (names x)⟩, k, false⟩, ⟨⟨site, .value (names x)⟩, v, false⟩]
  | .call site d args => numbered site (.argument d) args
  | .block site d args result =>
      numbered site (.yielded d) args ++ [⟨⟨site, .returned d⟩, result, false⟩]
  | .ifRead site d field v => [⟨⟨site, .fieldRead d field⟩, v, true⟩]
  | .classWrite site owner field v => [⟨⟨site, .shared owner field⟩, v, false⟩]

def plan (names : Names) : List Op → List Transfer
  | [] => []
  | op :: rest => transfers names op ++ plan (nextNames names op) rest

def deliver (input : Inputs) (t : Transfer) : List Arrival :=
  let c := read input t.source
  if t.tested && !truth c then [] else [⟨t.place, c⟩]

/-- Execution does not inspect the signatures. The history of pushes on
    one object, filtered by identity, gives its contents in order. -/
def run (input : Inputs) (names : Names) : List Op → List Arrival
  | [] => []
  | op :: rest => (transfers names op).flatMap (deliver input) ++ run input (nextNames names op) rest

def items (object : Nat) (trace : List Arrival) : List Cls :=
  trace.filterMap fun e => if e.place.slot = .item object then some e.cls else none

def keeps (lines : Lines) (a : Arrival) : Prop :=
  ∀ t, lines a.place.slot = some t → a.cls ∈ t

def risky (lines : Lines) (t : Transfer) : Bool :=
  match lines t.place.slot with
  | none => false
  | some ty =>
    let bad := fun c => (!t.tested || truth c) && !ty.contains c
    match t.source with
    | .known c => bad c
    | .outside _ => true
    | .optional _ c => bad 0 || bad c

def leaks (lines : Lines) (names : Names) (code : List Op) : List Place :=
  ((plan names code).filter (risky lines)).map Transfer.place

theorem execution (input : Inputs) (names : Names) (code : List Op) :
    run input names code = (plan names code).flatMap (deliver input) := by
  induction code generalizing names with
  | nil => rfl
  | cons op rest ih => simp [run, plan, ih]

theorem transfer_complete {lines : Lines} {input : Inputs} {t : Transfer} {e : Arrival}
    (arrives : e ∈ deliver input t) (bad : ¬ keeps lines e) :
    risky lines t = true ∧ t.place = e.place := by
  unfold deliver at arrives
  simp only at arrives
  split at arrives
  · simp at arrives
  next live =>
    simp only [List.mem_singleton] at arrives
    subst e
    refine ⟨?_, rfl⟩
    unfold keeps at bad
    cases t with
    | mk place src tested =>
      cases h : lines place.slot with
      | none => simp [h] at bad
      | some ty =>
        simp [h] at bad
        cases src <;> cases tested <;> simp_all [risky, read] <;> split at bad <;> simp_all [truth]

theorem complete {lines : Lines} {input : Inputs} {names : Names} {code : List Op} {e : Arrival}
    (seen : e ∈ run input names code) (bad : ¬ keeps lines e) :
    e.place ∈ leaks lines names code := by
  rw [execution] at seen
  obtain ⟨t, member, arrives⟩ := List.mem_flatMap.mp seen
  obtain ⟨risk, same⟩ := transfer_complete arrives bad
  exact List.mem_map.mpr ⟨t, List.mem_filter.mpr ⟨member, risk⟩, same⟩

end Sigfactory.Promises.Flow

namespace Sigfactory.Promises.Flow

/-- Restrict the general theorem to any family of places. This also
    covers a mix of operations, including assignments between writes. -/
def Covers (family : Slot → Prop) : Prop :=
  ∀ (lines : Lines) (input : Inputs) (names : Names) (code : List Op) (e : Arrival),
    family e.place.slot → e ∈ run input names code → ¬ keeps lines e →
    e.place ∈ leaks lines names code

theorem covers (family : Slot → Prop) : Covers family :=
  fun _ _ _ _ _ _ seen bad => complete seen bad

theorem fills_complete : Covers (fun slot => ∃ o, slot = .item o) := covers _
theorem hash_complete : Covers (fun slot => ∃ o, slot = .key o ∨ slot = .value o) := covers _
theorem block_complete : Covers (fun slot => ∃ d, slot = .returned d ∨ ∃ i, slot = .yielded d i) :=
  covers _
theorem arguments_complete : Covers (fun slot => ∃ d i, slot = .argument d i) := covers _
theorem tested_read_complete : Covers (fun slot => ∃ d x, slot = .fieldRead d x) := covers _
theorem class_variable_complete : Covers (fun slot => ∃ c x, slot = .shared c x) := covers _

/-- The list is empty after the named place is removed, yet an actual
    arrival there violates its type. No other leak could cover it. -/
def Needs (code : List Op) (place : Place) : Prop :=
  let lines : Lines := fun _ => some [2]
  let trace := run (fun _ => 3) id code
  leaks lines id code = [place] ∧
    (leaks lines id code).erase place = [] ∧
    ∃ e ∈ trace, e.place = place ∧ ¬ keeps lines e

private theorem witness {code : List Op} {p : Place}
    (one : leaks (fun _ => some [2]) id code = [p])
    (bad : (⟨p, 3⟩ : Arrival) ∈ run (fun _ => 3) id code) : Needs code p := by
  refine ⟨one, ?_, ⟨p, 3⟩, bad, rfl, ?_⟩
  · simp [one]
  · intro h
    exact (by decide : 3 ∉ ([2] : Ty)) (h [2] rfl)

def later : List Op :=
  [.push 1 8 (.known 2), .aliasOf 9 8, .push 2 9 (.outside 0)]

/-- Rebinding the local leaves the pushes on the original object intact. -/
theorem shared_items :
    items 8 (run (fun _ => 3) id (later ++ [.aliasOf 9 7, .push 3 9 (.known 2)])) = [2, 3] := by
  decide

theorem needs_fill : Needs later ⟨2, .item 8⟩ := witness (by decide) (by decide)
theorem needs_hash_key : Needs [.aliasOf 9 8, .put 2 9 (.outside 0) (.known 2)] ⟨2, .key 8⟩ :=
  witness (by decide) (by decide)
theorem needs_hash_value : Needs [.aliasOf 9 8, .put 2 9 (.known 2) (.outside 0)] ⟨2, .value 8⟩ :=
  witness (by decide) (by decide)
theorem needs_second_argument :
    Needs [.call 2 4 [.known 2, .outside 0, .known 2]] ⟨2, .argument 4 1⟩ :=
  witness (by decide) (by decide)
theorem needs_yield :
    Needs [.block 2 4 [.known 2, .outside 0] (.known 2)] ⟨2, .yielded 4 1⟩ :=
  witness (by decide) (by decide)
theorem needs_block_result :
    Needs [.block 2 4 [.known 2] (.outside 0)] ⟨2, .returned 4⟩ :=
  witness (by decide) (by decide)
theorem needs_tested_read :
    Needs [.ifRead 2 4 8 (.optional 0 3)] ⟨2, .fieldRead 4 8⟩ :=
  witness (by decide) (by decide)
theorem needs_class_variable :
    Needs [.classWrite 1 4 8 (.known 2), .classWrite 2 4 8 (.outside 0)] ⟨2, .shared 4 8⟩ :=
  witness (by decide) (by decide)

theorem truth_removes_nil :
    leaks (fun _ => some [2]) id [.ifRead 2 4 8 (.optional 0 2)] = [] := by decide

end Sigfactory.Promises.Flow

#print axioms Sigfactory.Promises.Flow.complete
#print axioms Sigfactory.Promises.Flow.fills_complete
#print axioms Sigfactory.Promises.Flow.hash_complete
#print axioms Sigfactory.Promises.Flow.block_complete
#print axioms Sigfactory.Promises.Flow.arguments_complete
#print axioms Sigfactory.Promises.Flow.tested_read_complete
#print axioms Sigfactory.Promises.Flow.class_variable_complete
#print axioms Sigfactory.Promises.Flow.shared_items
#print axioms Sigfactory.Promises.Flow.needs_fill
#print axioms Sigfactory.Promises.Flow.needs_hash_key
#print axioms Sigfactory.Promises.Flow.needs_hash_value
#print axioms Sigfactory.Promises.Flow.needs_second_argument
#print axioms Sigfactory.Promises.Flow.needs_yield
#print axioms Sigfactory.Promises.Flow.needs_block_result
#print axioms Sigfactory.Promises.Flow.needs_tested_read
#print axioms Sigfactory.Promises.Flow.needs_class_variable
#print axioms Sigfactory.Promises.Flow.truth_removes_nil

namespace Sigfactory.Promises

/-- A translation may interleave the two sorts of events. Erasing the
    transfers must leave a run of the original program, and erasing the
    original events must leave the transfers executed by the instructions. -/
abbrev Observation := Sum Event Flow.Arrival

def ordinary (trace : List Observation) : List Event :=
  trace.filterMap fun e => match e with
    | .inl a => some a
    | .inr _ => none

def crossing (trace : List Observation) : List Flow.Arrival :=
  trace.filterMap fun e => match e with
    | .inl _ => none
    | .inr a => some a

def location : Observation → Sum Leak Flow.Place
  | .inl a => .inl a.place
  | .inr a => .inr a.place

def respects (p : Program) (pr : Promises) (lines : Flow.Lines) : Observation → Prop
  | .inl a => Keeps p pr a
  | .inr a => Flow.keeps lines a

def combined (p : Program) (pr : Promises) (lines : Flow.Lines)
    (names : Flow.Names) (code : List Flow.Op) : List (Sum Leak Flow.Place) :=
  (leaks p pr).map Sum.inl ++ (Flow.leaks lines names code).map Sum.inr

theorem first_break_in_combined {p : Program} {pr : Promises} {lines : Flow.Lines}
    {names : Flow.Names} {code : List Flow.Op} {input : Flow.Inputs}
    {before after : List Observation} {e : Observation}
    (ord : ordered p = true) (ran : Did p (ordinary (before ++ e :: after)))
    (sent : crossing (before ++ e :: after) = Flow.run input names code)
    (safe : ∀ a ∈ before, respects p pr lines a)
    (broken : ¬ respects p pr lines e) :
    location e ∈ combined p pr lines names code := by
  cases e with
  | inl a =>
    have h : AllKeep p pr (ordinary before) := by
      intro b mem
      obtain ⟨v, hv, eq⟩ := List.mem_filterMap.mp mem
      cases v with
      | inl x =>
        change some x = some b at eq
        cases eq
        exact safe (.inl b) hv
      | inr => contradiction
    have step : Did p (ordinary before ++ a :: ordinary after) := by
      simpa [ordinary] using ran
    exact List.mem_append_left _ (List.mem_map.mpr
      ⟨a.place, first_break_is_listed ord step h broken, rfl⟩)
  | inr a =>
    have seen : a ∈ Flow.run input names code := by
      rw [← sent]
      simp [crossing]
    exact List.mem_append_right _ (List.mem_map.mpr ⟨a.place, Flow.complete seen broken, rfl⟩)

end Sigfactory.Promises

#print axioms Sigfactory.Promises.first_break_in_combined

namespace Sigfactory.Promises.Flow

/-- The first statement checks the one argument (a singleton list) or
    every rest argument. A failed check raises before any body read.
    Subsequent assignments have their own obligations. -/
def enter (accepted : Ty) : List Cls → Option (List Cls)
  | [] => some []
  | c :: cs => if c ∈ accepted then (enter accepted cs).map (c :: ·) else none

theorem reads_after_entry {accepted written : Ty} {args values : List Cls}
    (sound : ∀ c ∈ accepted, c ∈ written) (passed : enter accepted args = some values) :
    values = args ∧ ∀ c ∈ values, c ∈ written := by
  induction args generalizing values with
  | nil =>
    simp [enter] at passed
    subst values
    simp
  | cons c cs ih =>
    simp only [enter] at passed
    split at passed
    · rename_i ok
      cases rest : enter accepted cs with
      | none => simp [rest] at passed
      | some tail =>
        simp [rest] at passed
        subst values
        obtain ⟨rfl, safe⟩ := ih rest
        exact ⟨rfl, fun x hx => (List.mem_cons.mp hx).elim
          (fun eq => eq.symm ▸ sound c ok) (safe x)⟩
    · contradiction

theorem needs_unchanged_input :
    enter [2] [2] = some [2] ∧ (3 : Cls) ∉ [2] := by decide

end Sigfactory.Promises.Flow

#print axioms Sigfactory.Promises.Flow.reads_after_entry
#print axioms Sigfactory.Promises.Flow.needs_unchanged_input

namespace Sigfactory.Promises.Flow

/-- One possible dispatch and constant lookup. Several choices can share
    a body when the same short name may denote different classes. A body
    with no raising check passes the inputs through unchanged. -/
structure EntryChoice where
  body : Def
  accepted : Option Ty
  deriving DecidableEq, Repr

def EntryChoice.run (choice : EntryChoice) (args : List Cls) : Option (List Cls) :=
  match choice.accepted with
  | none => some args
  | some accepted => enter accepted args

def entryLeaks (written : Ty) (choices : List EntryChoice) : List EntryChoice :=
  choices.filter fun choice =>
    match choice.accepted with
    | none => true
    | some accepted => accepted.any fun c => decide (c ∉ written)

/-- The translation must include the body and guard actually selected.
    It may include other choices that Ruby never selects. -/
theorem entry_dispatch_complete {written : Ty} {choices : List EntryChoice}
    {choice : EntryChoice} {args values : List Cls}
    (possible : choice ∈ choices) (passed : choice.run args = some values)
    (broken : ∃ c ∈ values, c ∉ written) :
    choice ∈ entryLeaks written choices := by
  refine List.mem_filter.mpr ⟨possible, ?_⟩
  cases h : choice.accepted with
  | none => rfl
  | some accepted =>
    simp only [EntryChoice.run, h] at passed
    obtain ⟨c, hc, bad⟩ := broken
    have fits := (reads_after_entry (written := accepted) (fun _ hx => hx) passed).2
    exact List.any_eq_true.mpr ⟨c, fits c hc, decide_eq_true bad⟩

private theorem outside_finite_type (written : Ty) : ∃ n : Cls, ∀ c ∈ written, c < n := by
  induction written with
  | nil => exact ⟨0, by simp⟩
  | cons x xs ih =>
    obtain ⟨n, hn⟩ := ih
    refine ⟨max (x + 1) n, ?_⟩
    intro c hc
    rcases List.mem_cons.mp hc with rfl | h
    · exact Nat.le_max_left _ _
    · exact Nat.lt_of_lt_of_le (hn c h) (Nat.le_max_right _ _)

/-- For this model with unrestricted inputs, a singleton suffices to
    witness each listed choice. This does not prove the choice reachable
    in the Ruby program that supplied the overapproximation. -/
theorem entry_singleton_witness {written : Ty} {choices : List EntryChoice}
    {choice : EntryChoice} (listed : choice ∈ entryLeaks written choices) :
    choice ∈ choices ∧ ∃ c ∉ written, choice.run [c] = some [c] := by
  obtain ⟨possible, openChoice⟩ := List.mem_filter.mp listed
  refine ⟨possible, ?_⟩
  cases h : choice.accepted with
  | none =>
    obtain ⟨n, hn⟩ := outside_finite_type written
    exact ⟨n, fun mem => Nat.lt_irrefl n (hn n mem), by simp [EntryChoice.run, h]⟩
  | some accepted =>
    simp only [h] at openChoice
    obtain ⟨c, hc, bad⟩ := List.any_eq_true.mp openChoice
    exact ⟨c, of_decide_eq_true bad, by simp [EntryChoice.run, h, enter, hc]⟩

theorem needs_other_body :
    entryLeaks [2] [⟨1, some [2]⟩] = [] ∧
    entryLeaks [2] [⟨1, some [2]⟩, ⟨3, none⟩] = [⟨3, none⟩] ∧
    (EntryChoice.mk 3 none).run [7] = some [7] ∧ (7 : Cls) ∉ [2] := by decide

theorem needs_constant_lookup :
    entryLeaks [2] [⟨1, some [2]⟩] = [] ∧
    entryLeaks [2] [⟨1, some [2]⟩, ⟨1, some [7]⟩] = [⟨1, some [7]⟩] ∧
    (EntryChoice.mk 1 (some [7])).run [7] = some [7] ∧ (7 : Cls) ∉ [2] := by decide

end Sigfactory.Promises.Flow

#print axioms Sigfactory.Promises.Flow.entry_dispatch_complete
#print axioms Sigfactory.Promises.Flow.entry_singleton_witness
#print axioms Sigfactory.Promises.Flow.needs_other_body
#print axioms Sigfactory.Promises.Flow.needs_constant_lookup
