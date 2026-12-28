import CoreRuby
namespace Sigfactory.CoreRuby.Chain

inductive Rbs where
  | integer | string | nil | bool | symbol | untyped
  | inst (c : ClassId)
  | union (a b : Rbs)
  deriving DecidableEq, Repr

/-- `inst c` holds every object whose class has `c` among its ancestors. -/
def Rbs.holds (anc : ClassId → List ClassId) : Rbs → Val → Prop
  | .integer, .int _ => True
  | .string, .str _ => True
  | .nil, .nil => True
  | .bool, .bool _ => True
  | .symbol, .sym _ => True
  | .untyped, _ => True
  | .inst c, .obj _ k => AncTrans anc k c
  | .union a b, v => a.holds anc v ∨ b.holds anc v
  | _, _ => False

def ofTy : Ty → Rbs
  | .int => .integer | .str => .string | .nil => .nil | .bool => .bool
  | .sym => .symbol | .untyped => .untyped | .named c => .inst c

def ofUnion : List Ty → Rbs
  | [] => .untyped
  | [t] => ofTy t
  | t :: ts => .union (ofTy t) (ofUnion ts)

theorem ofTy_holds (anc) {v : Val} {t : Ty} (h : v.hasTy t) :
    (ofTy t).holds anc v := by
  cases t <;> cases v <;> simp_all [Val.hasTy, ofTy, Rbs.holds] <;> exact .refl _

theorem ofUnion_holds (anc) {v : Val} :
    ∀ {ts : List Ty}, v.inUnion ts → (ofUnion ts).holds anc v
  | [], h => by simp [ofUnion, Rbs.holds]
  | [t], ⟨u, hu, hv⟩ => by
      simp only [List.mem_singleton] at hu; subst hu; exact ofTy_holds anc hv
  | t :: t2 :: ts, ⟨u, hu, hv⟩ => by
      simp only [ofUnion, Rbs.holds]
      rcases List.mem_cons.mp hu with rfl | hu
      · exact .inl (ofTy_holds anc hv)
      · exact .inr (ofUnion_holds anc ⟨u, hu, hv⟩)

def deriveIvar (Γ : List String) (exprTy : Expr → Option Ty) (reach sub : Reach) (p : Program)
    (c : ClassId) (x : IvarName) : Option Rbs :=
  (inferIvarType Γ exprTy reach sub p c x).map ofUnion

theorem deriveIvar_sound {lib Γ exprTy reach sub p c x r}
    (hd : deriveIvar Γ exprTy reach sub p c x = some r)
    (hGamma : ExprTySound lib Γ p reach sub c exprTy)
    (hgiven : GivenSound lib Γ p reach sub c x)
    (hlib : ∀ ts, inferIvarType Γ exprTy reach sub p c x = some ts → LibSound lib Γ p reach sub c x ts)
    {self e s1 s2 out} (he : e ∈ p.topLevel)
    (hinv : ∀ ts, inferIvarType Γ exprTy reach sub p c x = some ts → IvarInv Γ p reach sub c x ts s1)
    (heval : Eval lib p self e s1 s2 out)
    :
    ∀ oid o, s2.heap oid = some o → AncTrans s2.ancestors o.klass c → r.holds s2.ancestors (o.ivars x) := by
  unfold deriveIvar at hd
  cases h : inferIvarType Γ exprTy reach sub p c x with
  | none => simp [h] at hd
  | some ts =>
    simp only [h, Option.map_some, Option.some.injEq] at hd
    subst hd
    intro oid o ho hc
    exact ofUnion_holds _
      ((inferIvarType_sound h hGamma hgiven (hlib ts h) he (hinv ts h) heval).2.2 oid o ho hc)

def deriveResult (Γ : List String) (exprTy : Expr → Option Ty) (reach sub : Reach)
    (p : Program) (c : ClassId) (m : MethodName) : Option Rbs :=
  (inferResultType Γ exprTy reach sub p c m).map ofUnion

theorem deriveResult_sound {lib Γ exprTy reach sub p c m r}
    (hd : deriveResult Γ exprTy reach sub p c m = some r)
    (hpre : ResultPremises lib Γ p reach sub c exprTy)
    {oid o anc body s1 s2 out}
    (hinv : ResultStateInv Γ p reach sub exprTy c s1)
    (ho : s1.heap oid = some o)
    (hancC : AncTrans s1.ancestors o.klass c)
    (hancM : AncTrans s1.ancestors o.klass anc)
    (hmeth : s1.methods anc m = some body)
    (heval : Eval lib p oid body s1 s2 out) :
    out ≠ .exhausted ∧ ∀ v, out = .val v → r.holds s2.ancestors v := by
  unfold deriveResult at hd
  cases h : inferResultType Γ exprTy reach sub p c m with
  | none => simp [h] at hd
  | some ts =>
    simp only [h, Option.map_some, Option.some.injEq] at hd
    subst r
    obtain ⟨hne, hv⟩ := inferResultType_sound h hpre hinv ho hancC hancM hmeth heval
    exact ⟨hne, fun v he => ofUnion_holds _ (hv v he)⟩

/-- Class identifiers in the input are fully qualified without a leading ::.
The parser round trip is a separate check on the printed text. -/
def Rbs.render : Rbs → String
  | .integer => "::Integer"
  | .string => "::String"
  | .nil => "nil"
  | .bool => "bool"
  | .symbol => "::Symbol"
  | .untyped => "untyped"
  | .inst c => "::" ++ c
  | .union a b => a.render ++ " | " ++ b.render

/-- A spelling specification for our small fragment, independent of the
printer. This does not model the RBS gem's parser or resolve class names. -/
inductive Spells : Rbs → String → Prop where
  | integer : Spells .integer "::Integer"
  | string : Spells .string "::String"
  | nil : Spells .nil "nil"
  | bool : Spells .bool "bool"
  | symbol : Spells .symbol "::Symbol"
  | untyped : Spells .untyped "untyped"
  | inst (c) : Spells (.inst c) ("::" ++ c)
  | union {a b x y} : Spells a x → Spells b y → Spells (.union a b) (x ++ " | " ++ y)

theorem render_spells (r : Rbs) : Spells r r.render := by
  induction r <;> simp only [Rbs.render] <;> constructor <;> assumption

/-- Only canonical names for non-generic literal classes are resolved.
Other strings may be arbitrary site text or internal tags. -/
def Rbs.resolved : Rbs → Bool
  | .inst c => c == "Float" || c == "Regexp"
  | .untyped => false
  | .union a b => a.resolved && b.resolved
  | _ => true

def emit : Option Rbs → Option String
  | none => none
  | some r => if r.resolved then some r.render else none

example : emit (some (.union .nil (.inst "::Integer"))) = none := by decide
example : emit (some (.inst "Float")) = some "::Float" := by decide
example : emit (some (.inst "Regexp")) = some "::Regexp" := by decide
example : emit (some (.inst "regexp")) = none := by decide
example : emit (some (.union .integer .untyped)) = none := by decide

theorem emit_spec {derived text} (h : emit derived = some text) :
    ∃ r, derived = some r ∧ Spells r text := by
  cases derived with
  | none => contradiction
  | some r =>
    simp [emit] at h
    obtain ⟨_, h⟩ := h
    exact ⟨r, rfl, h ▸ render_spells r⟩

theorem writeIvar_sound {lib Γ exprTy reach sub p c x text}
    (hd : emit (deriveIvar Γ exprTy reach sub p c x) = some text)
    (hGamma : ExprTySound lib Γ p reach sub c exprTy)
    (hgiven : GivenSound lib Γ p reach sub c x)
    (hlib : ∀ ts, inferIvarType Γ exprTy reach sub p c x = some ts → LibSound lib Γ p reach sub c x ts)
    {self e s1 s2 out} (he : e ∈ p.topLevel)
    (hinv : ∀ ts, inferIvarType Γ exprTy reach sub p c x = some ts → IvarInv Γ p reach sub c x ts s1)
    (heval : Eval lib p self e s1 s2 out) :
    ∃ r, Spells r text ∧ ∀ oid o, s2.heap oid = some o →
      AncTrans s2.ancestors o.klass c → r.holds s2.ancestors (o.ivars x) := by
  obtain ⟨r, hr, hs⟩ := emit_spec hd
  exact ⟨r, hs, deriveIvar_sound hr hGamma hgiven hlib he hinv heval⟩

theorem writeResult_sound {lib Γ exprTy reach sub p c m text}
    (hd : emit (deriveResult Γ exprTy reach sub p c m) = some text)
    (hpre : ResultPremises lib Γ p reach sub c exprTy)
    {oid o anc body s1 s2 out}
    (hinv : ResultStateInv Γ p reach sub exprTy c s1)
    (ho : s1.heap oid = some o)
    (hancC : AncTrans s1.ancestors o.klass c)
    (hancM : AncTrans s1.ancestors o.klass anc)
    (hmeth : s1.methods anc m = some body)
    (heval : Eval lib p oid body s1 s2 out) :
    ∃ r, Spells r text ∧ out ≠ .exhausted ∧ ∀ v, out = .val v → r.holds s2.ancestors v := by
  obtain ⟨r, hr, hs⟩ := emit_spec hd
  exact ⟨r, hs, deriveResult_sound hr hpre hinv ho hancC hancM hmeth heval⟩

#print axioms writeIvar_sound
#print axioms writeResult_sound
end Sigfactory.CoreRuby.Chain
