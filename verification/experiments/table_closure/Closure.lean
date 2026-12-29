import CoreRuby

open Sigfactory.CoreRuby
namespace TableClosure

abbrev Table := MethodName → Ty → Prop
abbrev Contracts := List String → Ty → Prop

-- Each call checks one edge. It never unfolds the callee.
inductive Checks (T : Table) (L : Contracts) : Expr → Ty → Prop where
  | lit : Checks T L (.lit t) t
  | write : Checks T L e t → Checks T L (.ivarWrite x e) t
  | seq : Checks T L b t → Checks T L (.seq a b) t
  | branch : Checks T L a t → Checks T L b t → Checks T L (.branch c a b) t
  | call : T m t → Checks T L (.call none m args blk) t
  | ext : L h t → Checks T L (.ext h r args blk) t

-- Ignore arbitrary effects after the last lookup. Only the evaluated prefix
-- must preserve dispatch. In particular an unrelated alias is no obligation.
def Frame (I : State → Prop) (lib : LibStep) (p : Program) : Expr → Prop
  | .ivarWrite _ e => Frame I lib p e
  | .seq first last =>
    (∀ i s u v, Eval lib p i first s u (.val v) → I s → I u) ∧ Frame I lib p last
  | .branch cond a b =>
    (∀ i s u v, Eval lib p i cond s u (.val v) → I s → I u) ∧
    Frame I lib p a ∧ Frame I lib p b
  | .call r _ args blk =>
    ∀ i s a b u v vs w, EvalOpt lib p i r s a v → EvalList lib p i args a b vs →
      EvalOpt lib p i blk b u w → I s → I u
  | _ => True

def Closed (T : Table) (L : Contracts) (I : State → Prop) (lib : LibStep) (p : Program) : Prop :=
  ∀ s, I s → ∀ k m e t, s.methods k m = some e → T m t →
    Checks T L e t ∧ Frame I lib p e


def Library (L : Contracts) (lib : LibStep) : Prop :=
  ∀ h s u v t, lib h s u v → L h t → v.hasTy t

theorem sound {T L lib p} {I : State → Prop} (closed : Closed T L I lib p) (library : Library L lib)
    {i e s u out} (run : Eval lib p i e s u out) :
    Frame I lib p e → I s → ∀ t, Checks T L e t → ∀ v, out = .val v → v.hasTy t := by
  induction run using Eval.rec
    (motive_2 := fun _ _ _ _ _ _ => True)
    (motive_3 := fun _ _ _ _ _ _ => True) with
  | nil | none | cons | some => trivial
  | ivarWrite _ ih =>
    intro fr h t c v eq
    cases c with | write a => exact ih (by simpa [Frame] using fr) h t a v eq
  | seq step _ _ ih | branchTrue step _ _ ih | branchFalse step _ _ ih =>
    intro fr h t c v eq
    simp only [Frame] at fr
    apply ih (by first | exact fr.2 | exact fr.2.1 | exact fr.2.2) (fr.1 _ _ _ _ step h) t _ v eq
    cases c <;> assumption
  | callSelf ha hb _ _ lookup _ args blk ih =>
    intro fr h t c v eq
    rw [Frame] at fr
    have cl := fr _ _ _ _ _ _ _ _ .none ha hb h
    cases c with | call m =>
      obtain ⟨ch, effects⟩ := closed _ cl _ _ _ _ lookup m
      exact ih effects cl t ch v eq
  | ext _ _ _ step _ _ _ =>
    intro fr h t c v eq
    cases eq
    cases c with | ext l => exact library _ _ _ _ _ step l
  | _ =>
    intro fr h t check v eq
    cases check <;> cases eq
    all_goals try assumption

-- Give each emitted primitive result a meaning independent of the Ruby writer.
def accepts (spelling : String) (v : Val) : Prop :=
  match v with
  | .int _ => spelling = "::Integer"
  | .str _ => spelling = "::String"
  | .sym _ => spelling = "::Symbol"
  | .nil => spelling = "nil"
  | .bool _ => spelling = "bool"
  | .obj .. => False

def render : Ty → Option String
  | .int => some "::Integer"
  | .str => some "::String"
  | .sym => some "::Symbol"
  | .nil => some "nil"
  | .bool => some "bool"
  | _ => none

def Result (T : Table) (L : Contracts) (e : Expr) (spelling : String) : Prop :=
  ∀ {I : State → Prop} {lib p i s u v}, Closed T L I lib p → Library L lib →
    Frame I lib p e → I s → Eval lib p i e s u (.val v) → accepts spelling v

theorem emit {T L e t spelling} (checked : Checks T L e t)
    (written : render t = some spelling) : Result T L e spelling := by
  intro I lib p i s u v closed law frame initial run
  have typed := sound closed law run frame initial t checked v rfl
  cases t <;> cases v <;> simp_all [render, Val.hasTy, accepts]

-- If there are no dependencies on other application methods, no frame
-- assumption is necessary. Neither allocation nor mutation is forbidden.
theorem freeFrame (lib p e) : Frame (fun _ => True) lib p e := by
  induction e using Frame.induct <;> simp_all [Frame]

theorem independent {L e spelling} (result : Result (fun _ _ => False) L e spelling)
    {lib p i s u v} (law : Library L lib) (run : Eval lib p i e s u (.val v)) :
    accepts spelling v :=
  result (I := fun _ => True) (fun _ _ _ _ _ _ _ h => False.elim h) law
    (freeFrame lib p e) trivial run

#print axioms emit
#print axioms independent

namespace Shop

def price := Expr.ext ["int", "1"] none [] none
def stable (s : State) := s.methods = fun k m =>
  if k = "Shop" ∧ m = "price" then some price else none

def reply (h : List String) : Val :=
  if h = ["bool", "2"] then .bool true else if h = ["str", "3"] then .str "tea" else .int 7

def external : LibStep := fun h s u v => u = s ∧ v = reply h
def rows : Table := fun m t => m = "price" ∧ t = .int
def contracts : Contracts := fun h t =>
  (h = ["int", "1"] ∧ t = .int) ∨ (h = ["bool", "2"] ∧ t = .bool) ∨ (h = ["str", "3"] ∧ t = .str)

def shop : State :=
  ⟨fun _ => some ⟨"Shop", fun _ => .nil⟩,
   fun k m => if k = "Shop" ∧ m = "price" then some price else none,
   fun _ _ => none, fun _ => [], fun _ => none⟩

def program : Program := ⟨[⟨"Shop", none, [⟨"price", price⟩]⟩], []⟩
def order := Expr.seq (.ext ["bool", "2"] none [] none)
  (.seq (.ext ["str", "3"] none [] none) (.ivarWrite "@total" (.call none "price" [] none)))

theorem preserves {i tags s u v}
    (run : Eval external program i (.ext tags none [] none) s u (.val v)) (h : stable s) :
    stable u := by
  cases run with
  | ext r a b step =>
    cases r
    cases a
    cases b
    rw [step.1]
    exact h

theorem witness :
    Eval external program 0 order shop (shop.writeIvar 0 "@total" (.int 7)) (.val (.int 7)) ∧
    ∀ u v, Eval external program 0 order shop u (.val v) → v.hasTy .int := by
  have closed : Closed rows contracts stable external program := by
    intro s h k m e t lookup row
    rw [show s.methods = _ from h] at lookup
    dsimp only at lookup
    split at lookup
    · cases lookup
      exact ⟨.ext (.inl ⟨rfl, row.2⟩), by simp [Frame, price]⟩
    · contradiction
  have law : Library contracts external := by
    intro h s u v t step c
    rw [step.2]
    rcases c with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> trivial
  constructor
  · refine .seq (v1 := .bool true) (.ext .none .nil .none ⟨rfl, rfl⟩) ?_
    refine .seq (v1 := .str "tea") (.ext .none .nil .none ⟨rfl, rfl⟩) ?_
    exact .ivarWrite (.callSelf .nil .none (o := ⟨"Shop", fun _ => .nil⟩) rfl (.refl "Shop")
      (body := price) rfl (.ext .none .nil .none ⟨rfl, rfl⟩))
  · intro u v run
    have frame : Frame stable external program order := by
      simp only [Frame, order]
      refine ⟨fun _ _ _ _ => preserves, fun _ _ _ _ => preserves, ?_⟩
      intro i s a b u v vs w hr ha hb h
      cases hr
      cases ha
      cases hb
      exact h
    exact sound closed law run frame rfl .int
      (.seq (.seq (.write (.call ⟨rfl, rfl⟩)))) v rfl

end Shop
#print axioms sound
#print axioms Shop.witness
end TableClosure
