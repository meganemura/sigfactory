import Promises

namespace Sigfactory.Promises.CheckedCall

variable {p : Program} {pr : Promises}

def Accepts (ok : Leak → Prop) (ls : List Leak) : Prop := ∀ l ∈ ls, ok l

theorem append (ok : Leak → Prop) (xs ys : List Leak) :
    Accepts ok (xs ++ ys) ↔ Accepts ok xs ∧ Accepts ok ys := by
  simp [Accepts, or_imp, forall_and]

#print axioms append

/-- An entry needs a check only at a target that may receive an
    incompatible argument and whose place is not already covered. -/
theorem entries (site : Site) (r : Receiver) (arg : Option Ty) (ds : List Def)
    (ok : Leak → Prop) (ready : ∀ d, ok (.unready site d)) :
    Accepts ok (entering p pr site r arg ds) ↔
      ∀ d ∈ ds, agrees p arg (pr.takes d) = true ∨ ok (.arg site d) := by
  simp [Accepts, entering, List.mem_append, or_imp]
  grind

#print axioms entries

variable (g : Scope) (site at_ : Site) (r a : Expr) (ns : Option (List Name))
  (ty : Ty) (asked : Asked)

/-- Keep the same exceptions as a_check_closes_the_call. The place
    identifiers of nested expressions need not be distinct. -/
def allowedHere (p : Program) (pr : Promises) (g : Scope) (site : Site) (r a : Expr)
    (l : Leak) : Prop :=
  l ∈ leaksIn p pr g r ∨ l ∈ leaksIn p pr (g.step p pr r) a ∨ ∃ d, l = .unready site d

def possible (p : Program) (pr : Promises) (g : Scope) (r : Expr) (ns : Option (List Name)) :=
  targets p (if r.isSelf then g.self else typeOf p pr g r) ns

theorem checked :
    Accepts (allowedHere p pr g site r a)
      (leaksIn p pr g (.call site r ns (.check at_ asked ty a))) ↔
    let known := typeOf p pr (g.step p pr r) a
    let own := answering p known asked
    let ok := allowedHere p pr g site r a
    Accepts ok (entering p pr at_ (bare none) none own) ∧
    (ok (.question at_) ∨
      (own = [] ∧ (known.isSome = true ∨ ∀ c ∈ classes p ty, pr.full c = []))) ∧
    ∀ d ∈ possible p pr g r ns, agrees p (some ty) (pr.takes d) = true ∨ ok (.arg site d) := by
  have recv : Accepts (allowedHere p pr g site r a) (leaksIn p pr g r) :=
    fun _ m => .inl m
  have val : Accepts (allowedHere p pr g site r a) (leaksIn p pr (g.step p pr r) a) :=
    fun _ m => .inr (.inl m)
  have ready (d : Def) : allowedHere p pr g site r a (.unready site d) :=
    .inr (.inr ⟨d, rfl⟩)
  simp only [leaksIn, append, recv, val, true_and, typeOf, entries _ _ _ _ _ ready]
  have dest (late : Scope) : (receiver p pr g late r).type =
      (if r.isSelf then g.self else typeOf p pr g r) := by
    unfold receiver
    split <;> rfl
  rw [dest]
  simp only [possible, and_assoc]
  have question (b : Bool) (ok : Leak → Prop) :
      Accepts ok (if b then [] else [.question at_]) ↔ ok (.question at_) ∨ b = true := by
    cases b <;> simp [Accepts]
  rw [question]
  simp only [Bool.and_eq_true, Bool.or_eq_true, List.all_eq_true, List.isEmpty_iff]

#print axioms checked

/-- A simpler sufficient condition independent of repeated place names.
    A known input already carries the fullness guarantee. -/
theorem localCall
    (rubys : answering p (typeOf p pr (g.step p pr r) a) asked = [])
    (finished : (typeOf p pr (g.step p pr r) a).isSome = true ∨
      ∀ c ∈ classes p ty, pr.full c = [])
    (compatible : ∀ d ∈ possible p pr g r ns, agrees p (some ty) (pr.takes d) = true) :
    Accepts (allowedHere p pr g site r a)
      (leaksIn p pr g (.call site r ns (.check at_ asked ty a))) := by
  apply (checked g site at_ r a ns ty asked).mpr
  exact ⟨by simp [rubys, Accepts, entering], .inr ⟨rubys, finished⟩,
    fun d m => .inl (compatible d m)⟩

#print axioms localCall

/-- Recover the original statement from the local criterion. -/
theorem original (g : Scope) (site at_ : Site) (r a : Expr) (ns : Option (List Name)) (type : Ty)
    (asked : Asked) (rubys : answering p (typeOf p pr (g.step p pr r) a) asked = [])
    (plain : ∀ c ∈ classes p type, pr.full c = [])
    (line : ∀ d, pr.takes d = none ∨ pr.takes d = some type) :
    ∀ l ∈ leaksIn p pr g (.call site r ns (.check at_ asked type a)),
      l ∈ leaksIn p pr g r ∨ l ∈ leaksIn p pr (g.step p pr r) a ∨ ∃ d, l = .unready site d := by
  apply localCall g site at_ r a ns type asked rubys (.inr plain)
  intro d _
  have same : fits p type type = true := by
    simp only [fits, List.all_eq_true, List.any_eq_true]
    exact fun c m => ⟨c, m, by simp [under]⟩
  rcases line d with h | h <;> simp [agrees, h, same]

#print axioms original

/-- Without a nested leak at these places, each local condition is
    necessary. No freshness condition on any other place is needed. -/
theorem fresh
    (question : ¬ allowedHere p pr g site r a (.question at_))
    (args : ∀ d ∈ possible p pr g r ns, ¬ allowedHere p pr g site r a (.arg site d)) :
    Accepts (allowedHere p pr g site r a)
      (leaksIn p pr g (.call site r ns (.check at_ asked ty a))) ↔
    answering p (typeOf p pr (g.step p pr r) a) asked = [] ∧
    ((typeOf p pr (g.step p pr r) a).isSome = true ∨ ∀ c ∈ classes p ty, pr.full c = []) ∧
    ∀ d ∈ possible p pr g r ns, agrees p (some ty) (pr.takes d) = true := by
  constructor
  · intro h
    obtain ⟨_, q, fine⟩ := (checked g site at_ r a ns ty asked).mp h
    obtain ⟨rubys, done⟩ := q.resolve_left question
    exact ⟨rubys, done, fun d m => (fine d m).resolve_right (args d m)⟩
  · rintro ⟨rubys, done, fine⟩
    exact localCall g site at_ r a ns ty asked rubys done fine

#print axioms fresh

/-- Both forms use the receiver of the question. For a class check
    this is the class object, independent of the value being checked. -/
def askedType (known : Option Ty) : Asked → Option Ty
  | .value _ => known
  | .object c _ => some [c]

theorem eitherReceiver (known : Option Ty) (q : Asked) :
    answering p known q = [] ↔
      ∀ c d, (c, q.name, d) ∈ p.answers →
        ∃ t, askedType known q = some t ∧ c ∉ classes p t := by
  have same : answering p known q = answering p (askedType known q) (.value q.name) := by
    cases q <;> rfl
  rw [same]
  cases h : askedType known q <;>
    simp [answering, targets, reaches, admits, List.filter_eq_nil_iff]
  · exact ⟨fun f c d m => f c q.name d m rfl, fun f c m d row eq => f c d (eq ▸ row)⟩
  · exact ⟨fun f c d m inside => f c q.name d m inside rfl,
      fun f c m d row inside eq => f c d (eq ▸ row) inside⟩

#print axioms eitherReceiver

theorem originalValue (k : Option Ty) (n : Name) :
    answering p k (.value n) = [] ↔
      ∀ c d, (c, n, d) ∈ p.answers → ∃ t, k = some t ∧ c ∉ classes p t :=
  eitherReceiver k (.value n)

#print axioms originalValue

theorem classReceiver (known : Option Ty) (c : Cls) (n : Name) :
    answering p known (.object c n) = [] ↔
      (∀ d, (c, n, d) ∉ p.answers) ∧
      ∀ b d, (b, c) ∈ p.above → (b, n, d) ∉ p.answers := by
  rw [eitherReceiver]
  simp [askedType, Asked.name, classes]
  grind

#print axioms classReceiver

/-- The hypothesis of asking_the_class is sufficient, but only
    descendants that actually answer this name can add a target. -/
theorem originalClass (k : Option Ty) (c : Cls) (n : Name) (alone : ∀ b, (b, c) ∉ p.above) :
    answering p k (.object c n) = [] ↔ ∀ d, (c, n, d) ∉ p.answers := by
  rw [classReceiver]
  exact ⟨And.left, fun h => ⟨h, fun b _ m => (alone b m).elim⟩⟩

#print axioms originalClass

namespace Example
open Shop

def rules : Promises := { Shop.lines with
  takes := fun d => if d = 0 then some [user] else some [guest]
  full := fun c => if c = admin then [0] else [] }

def scope : Scope := ⟨none, [some [admin]], [], false⟩
def deskProgram := Shop.program .self
def call (name : Name) (value : Expr) :=
  Expr.call 1 (.made desk) (some [name]) (.check 2 (.value 7) [admin] value)

/-- A known Admin may be passed to notify(User). A method with a
    different name accepts only Guest. Admin has a required field. -/
theorem strict :
    leaksIn deskProgram rules scope (call notify (.var 0)) = [] ∧
    rules.full admin ≠ [] ∧ admin ∈ classes deskProgram [admin] ∧
    rules.takes 0 ≠ none ∧ rules.takes 0 ≠ some [admin] ∧
    agrees deskProgram (some [admin]) (rules.takes 1) = false ∧
    leaksIn deskProgram rules scope (call log (.var 0)) = [.arg 1 1] ∧
    leaksIn deskProgram rules scope (call notify (.outer 3 none)) = [.question 2] := by
  decide

#print axioms strict

/-- The same subclass relation is harmless for an unrelated name,
    but introduces a target as soon as the name matches. -/
theorem descendant :
    let p := { deskProgram with answers := [(admin, 7, 0)] }
    (admin, user) ∈ p.above ∧
    answering p none (.object user 8) = [] ∧
    answering p none (.object user 7) = [0] := by
  decide

#print axioms descendant

end Example
end Sigfactory.Promises.CheckedCall
