import DeriveRbs

namespace Sigfactory.CoreRuby.Chain.Shop

def write : Expr := .ivarWrite "@count" (.lit .int)
def cart : Program := ⟨[⟨"Cart", none, [⟨"price", .lit .int⟩]⟩], [write]⟩
def initial : State where
  heap := fun id => if id = 0 then some ⟨"Cart", fun _ => .nil⟩ else none
  methods := fun owner name =>
    if owner = "Cart" ∧ name = "price" then some (.lit .int) else none
  singletonMethods := fun _ _ => none
  ancestors := fun _ => []
  consts := fun _ => none

def reach : Reach := fun _ _ => true
def sub : Reach := fun _ k => k == "Cart"
def literal : Expr → Option Ty
  | .lit t => some t
  | _ => none
def lib : LibStep := fun _ _ _ _ => False

theorem premises : ResultPremises lib [] cart reach sub "Cart" literal where
  exprTy_sound := by
    intro x ts self e s1 s2 v t ht _ he
    cases e <;> simp [literal] at ht
    subst t
    cases he with
    | lit h => exact h
  given_sound := by
    intro x x' ts self site ty inner s1 s2 v _ hm
    simp [Program.writesReachable, cart, reach, write, Expr.writesTo] at hm
  lib_structural := by simp [LibSound, lib]
  lib_typed := by simp [LibSound, lib]
  lib_frame := by simp [LibFrame, lib]

theorem invariant : ResultStateInv [] cart reach sub literal "Cart" initial := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [State.methodsFrom, initial, cart]
  · simp [State.methodsExactOn, initial, cart, reach]
  · simp [State.ancestorsWithin, initial]
  · simp [State.subWithin, initial]
  · simp [State.singletonsClean, initial]
  · simp [reach]
  · intro k hk
    have h : k = "Cart" := by simpa [sub] using hk
    subst k
    exact ⟨_, List.mem_cons_self, rfl⟩
  · simp [State.singletonsPlain, initial]
  · intro x ts ht oid o ho _
    simp [initial] at ho
    obtain ⟨_, rfl⟩ := ho
    unfold inferIvarType at ht
    split at ht
    · contradiction
    · split at ht
      · cases ht
        exact ⟨.nil, List.mem_cons_self, by simp [Val.hasTy]⟩
      · contradiction

theorem price :
    Rbs.integer.holds initial.ancestors (.int 7) := by
  have ev : Eval lib cart 0 (.lit .int) initial initial (.val (.int 7)) :=
    .lit (by simp [Val.hasTy])
  have hd : deriveResult [] literal reach sub cart "Cart" "price" = some .integer := by
    unfold deriveResult inferResultType
    rw [inferResultTypeFuel]
    change Option.map ofUnion (inferExprResultTy 2 [] literal reach sub cart "Cart" (.lit .int)) = _
    rw [inferExprResultTy]
    rfl
  exact (deriveResult_sound hd premises invariant (oid := 0)
    (o := ⟨"Cart", fun _ => .nil⟩) rfl (.refl _) (.refl _) rfl ev).2 _ rfl

theorem count :
    (Rbs.union .nil .integer).holds initial.ancestors (.int 1) := by
  have ev : Eval lib cart 0 write initial (initial.writeIvar 0 "@count" (.int 1)) (.val (.int 1)) :=
    .ivarWrite (.lit (by simp [Val.hasTy]))
  have hd : deriveIvar [] literal reach sub cart "Cart" "@count" =
      some (.union .nil .integer) := by decide
  have inv : ∀ ts, inferIvarType [] literal reach sub cart "Cart" "@count" = some ts →
      IvarInv [] cart reach sub "Cart" "@count" ts initial := by
    intro ts ht
    obtain ⟨a, _, b, c, d, e, f, _, g⟩ := invariant
    exact ⟨g _ _ ht, a, b, c, d, e, f⟩
  exact deriveIvar_sound hd premises.exprTy_sound (premises.given_sound _)
    (premises.lib_typed _) (by simp [cart]) inv ev 0
    ⟨"Cart", fun y => if y = "@count" then .int 1 else .nil⟩ rfl (.refl _)

#print axioms price
#print axioms count
end Sigfactory.CoreRuby.Chain.Shop
