import CoreRuby

/- A receiver and a result can have unrelated types. Inspect every entry
reachable after argument and block evaluation, including inherited bodies. -/
open Sigfactory.CoreRuby
namespace Chain.Receiver

def Returns (lib : LibStep) (p : Program) (i : ObjId) (s : State) (e : Expr) (t : Ty) :=
  ∀ u v, Eval lib p i e s u (.val v) → v.hasTy t

def Lookup (lib : LibStep) (p : Program) (s : State) (k : ClassId)
    (name : MethodName) (t : Ty) :=
  ∀ i owner body, (s.heap i).map Obj.klass = some k →
    AncTrans s.ancestors k owner → s.methods owner name = some body →
    Returns lib p i s body t

theorem send {lib p i s recv k name args block t}
    (receiver : Returns lib p i s recv (.named k))
    (dispatch : ∀ a b c rid vs vb,
      Eval lib p i recv s a (.val (.obj rid k)) →
      EvalList lib p i args a b vs → EvalOpt lib p i block b c vb →
      Lookup lib p c k name t) :
    Returns lib p i s (.call (some recv) name args block) t := by
  intro u v run
  cases run with
  | callRecv hr ha hb heap anc found body =>
    have eq := receiver _ _ hr
    simp only [Val.hasTy] at eq
    subst k
    exact dispatch _ _ _ _ _ _ hr ha hb _ _ _ heap anc found _ _ body

-- The class may vary across executions. Coverage is checked at the actual
-- dispatch state. A list of matching names alone cannot discharge it.
theorem family {lib p i s recv name args block t}
    (allowed : ClassId → Prop)
    (cover : ∀ a rid k, Eval lib p i recv s a (.val (.obj rid k)) → allowed k)
    (dispatch : ∀ k, allowed k → ∀ a b c rid vs vb,
      Eval lib p i recv s a (.val (.obj rid k)) →
      EvalList lib p i args a b vs → EvalOpt lib p i block b c vb →
      Lookup lib p c k name t) :
    Returns lib p i s (.call (some recv) name args block) t := by
  intro u v run
  cases run with
  | callRecv hr ha hb heap anc found body =>
    exact dispatch _ (cover _ _ _ hr) _ _ _ _ _ _ hr ha hb _ _ _ heap anc found _ _ body

#print axioms family
namespace Shop

def program : Program := ⟨[], []⟩
def lib : LibStep := fun _ _ _ _ => False
def initial : State :=
  { heap := fun i => if i = 0 then some ⟨"Sale", fun _ => .nil⟩
                     else some ⟨"Shop", fun _ => .str "tea"⟩
    methods := fun k m => if k = "Shop" ∧ m = "title" then some (.ivarRead "@title") else none
    ancestors := fun _ => []
    singletonMethods := fun _ _ => none
    consts := fun _ => none }

def stored := initial.writeIvar 0 "@shop" (.obj 1 "Shop")
def read : Expr := .ivarRead "@shop"
def request : Expr := .call (some read) "title" [] none

theorem owner : Returns lib program 0 stored read (.named "Shop") := by
  intro u v run
  cases run with
  | ivarRead h =>
    simp [stored, State.writeIvar, initial] at h
    subst_vars
    simp [Val.hasTy]

theorem lookup : Lookup lib program stored "Shop" "title" .str := by
  intro i k body heap _ found u v run
  simp [stored, State.writeIvar, initial] at found
  obtain ⟨_, rfl⟩ := found
  cases run with
  | ivarRead h =>
    by_cases zero : i = 0
    · simp [zero, stored, State.writeIvar, initial] at heap
    · simp [zero, stored, State.writeIvar, initial] at h
      subst_vars
      trivial

theorem witness :
    Eval lib program 0 (.ivarWrite "@shop" (.lit (.named "Shop"))) initial
      stored (.val (.obj 1 "Shop")) ∧
    Eval lib program 0 request stored stored (.val (.str "tea")) ∧
    Returns lib program 0 stored request .str := by
  refine ⟨.ivarWrite (.lit rfl), ?_, send owner ?_⟩
  · exact .callRecv (rid := 1) (rklass := "Shop") (body := .ivarRead "@title")
      (.ivarRead (o := ⟨"Sale", fun x => if x = "@shop" then .obj 1 "Shop" else .nil⟩) rfl)
      .nil .none rfl (.refl _) rfl
      (.ivarRead (o := ⟨"Shop", fun _ => .str "tea"⟩) rfl)
  · intro a b c rid vs vb hr ha hb
    have stable : ∀ u out, Eval lib program 0 read stored u out → u = stored := by
      intro u out h
      cases h
      rfl
    have eq := stable _ _ hr
    subst a
    cases ha
    cases hb
    exact lookup
end Shop

#print axioms send
#print axioms Shop.witness
end Chain.Receiver
