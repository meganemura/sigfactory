import Closure

open Sigfactory.CoreRuby
namespace TableClosure.Entry

abbrev Sites := List (List Expr)

-- A column of a nonempty finite table. The other arguments remain arbitrary.
def Checked (sites : Sites) (index : Nat) (tag : Ty) : Prop :=
  sites ≠ [] ∧ ∀ args ∈ sites, args[index]? = some (.lit tag)

-- The set of actual entry expressions is independent of the inferred tag.
def Covers (enters : List Expr → Prop) (sites : Sites) : Prop :=
  ∀ args, enters args → args ∈ sites

-- Recover the actual intermediate state. A previous argument may have
-- changed it, and a later argument may change it again.
theorem argument_source {lib p i args s u values arg} {index : Nat}
    (run : EvalList lib p i args s u values)
    (found : args[index]? = some arg) :
    ∃ prefixValues before after v,
      EvalList lib p i (args.take index) s before prefixValues ∧
      Eval lib p i arg before after (.val v) ∧ values[index]? = some v := by
  induction index generalizing args s values with
  | zero =>
    cases run with
    | nil => contradiction
    | cons first rest =>
      simp only [List.getElem?_cons_zero, Option.some.injEq] at found
      subst_vars
      exact ⟨_, _, _, _, .nil, first, rfl⟩
  | succ n ih =>
    cases run with
    | nil => contradiction
    | cons first rest =>
      obtain ⟨_, _, _, _, prior, step, atValue⟩ := ih rest found
      exact ⟨_, _, _, _, .cons first prior, step, atValue⟩

-- A producer's checked result becomes a consumer's argument. Only the
-- prefix of the list needs to preserve the dispatch invariant.
theorem from_results {sites : Sites} {index : Nat} {tag spelling T L lib p enters i args s u values}
    {I : State → Prop}
    (checked : ∀ row ∈ sites, ∃ e, row[index]? = some e ∧ Checks T L e tag ∧ Frame I lib p e)
    (printed : render tag = some spelling)
    (closed : Closed T L I lib p) (library : Library L lib)
    (prefixSafe : ∀ row ∈ sites, ∀ j a b vs, EvalList lib p j (row.take index) a b vs → I a → I b)
    (covers : Covers enters sites) (entered : enters args) (initial : I s)
    (run : EvalList lib p i args s u values) :
    ∃ v, values[index]? = some v ∧ accepts spelling v := by
  have member := covers _ entered
  obtain ⟨e, found, proof, frame⟩ := checked _ member
  obtain ⟨_, _, _, v, prior, step, atValue⟩ := argument_source run found
  exact ⟨v, atValue, emit proof printed closed library frame (prefixSafe _ member _ _ _ _ prior initial) step⟩

-- At a covered entry, every completed argument evaluation delivers the
-- advertised value in this position. No postcondition on the callee is used.
def Advertised (sites : Sites) (index : Nat) (spelling : String) : Prop :=
  ∀ {enters lib p i args s u values},
    Covers enters sites → enters args → EvalList lib p i args s u values →
    ∃ v, values[index]? = some v ∧ accepts spelling v

theorem checked_calls {sites index tag spelling}
    (checked : Checked sites index tag)
    (printed : render tag = some spelling) :
    Advertised sites index spelling := by
  intro enters lib p i args s u values covers entered run
  obtain ⟨_, _, _, v, _, step, found⟩ := argument_source run (checked.2 args (covers _ entered))
  cases step with
  | lit typed =>
    refine ⟨v, found, ?_⟩
    cases tag <;> cases v <;> simp_all [render, accepts, Val.hasTy]

namespace Shop
def args : List Expr := [.ivarWrite "@count" (.lit .int), .lit .str]
def enters (es : List Expr) := es = args
def body := Expr.lit .bool
def scope : State :=
  ⟨fun _ => some ⟨"Shop", fun _ => .nil⟩,
   fun k m => if k = "Shop" ∧ m = "buy" then some body else none,
   fun _ _ => none, fun _ => [], fun _ => none⟩
def program : Program := ⟨[⟨"Shop", none, [⟨"buy", body⟩]⟩], []⟩
def noLib : LibStep := fun _ _ _ _ => False
def changed := scope.writeIvar 0 "@count" (.int 1)

theorem witness :
    Covers enters [args] ∧ Checked [args] 1 .str ∧
    EvalList noLib program 0 args scope changed [.int 1, .str "tea"] ∧
    Eval noLib program 0 (.call none "buy" args none) scope changed (.val (.bool true)) ∧
    Advertised [args] 1 "::String" := by
  have checked : Checked [args] 1 .str := by simp [Checked, args]
  have run : EvalList noLib program 0 args scope changed [.int 1, .str "tea"] :=
    .cons (.ivarWrite (.lit trivial)) (.cons (.lit trivial) .nil)
  refine ⟨by simp [Covers, enters], checked, run, ?_, checked_calls checked rfl⟩
  exact .callSelf run .none (o := ⟨"Shop", fun x => if x = "@count" then .int 1 else .nil⟩)
    rfl (.refl "Shop") (body := body) rfl (.lit trivial)


-- The same buy call now supplies the first argument of a second invocation.
def consumeArgs : List Expr := [.call none "buy" args none]
def answer : Table := fun m t => m = "buy" ∧ t = .bool
def unchanged (s : State) := s.methods = scope.methods

theorem producer :
    EvalList noLib program 0 consumeArgs scope changed [.bool true] ∧
    ∀ u vs, EvalList noLib program 0 consumeArgs scope u vs →
      ∃ v, vs[0]? = some v ∧ accepts "bool" v := by
  have closed : Closed answer (fun _ _ => False) unchanged noLib program := by
    intro s h k m e t lookup row
    rw [show s.methods = _ from h] at lookup
    simp only [scope] at lookup
    split at lookup
    · cases lookup
      rw [row.2]
      exact ⟨.lit, by simp [Frame, body]⟩
    · contradiction
  have checked : ∀ row ∈ [consumeArgs], ∃ e, row[0]? = some e ∧
      Checks answer (fun _ _ => False) e .bool ∧ Frame unchanged noLib program e := by
    intro row member
    have : row = consumeArgs := by simpa using member
    subst row
    refine ⟨.call none "buy" args none, rfl, .call ⟨rfl, rfl⟩, ?_⟩
    rw [Frame]
    intro i s a b u v vs w receiver inputs block initial
    cases receiver
    cases block
    cases inputs with
    | cons first rest =>
      cases first with
      | ivarWrite value =>
        cases value
        cases rest with
        | cons second last =>
          cases second
          cases last
          exact initial
  have coverage : Covers (fun es => es = consumeArgs) [consumeArgs] := by simp [Covers]
  refine ⟨.cons witness.2.2.2.1 .nil, ?_⟩
  intro u vs run
  refine from_results checked rfl closed (fun _ _ _ _ _ step => False.elim step)
    ?_ coverage rfl rfl run
  intro row _ i s u values prefixRun initial
  simp only [List.take_zero] at prefixRun
  cases prefixRun
  exact initial

end Shop
#print axioms Shop.producer
#print axioms from_results
#print axioms checked_calls
#print axioms Shop.witness
end TableClosure.Entry
