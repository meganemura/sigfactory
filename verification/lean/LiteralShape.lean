import NeverBlank
namespace Sigfactory.LiteralShape
open NeverBlank

structure Decl where
  instanceOnly : Bool
  publiclyVisible : Bool
  localScope : Bool
  extendsParent : Bool
  overloads : List String
  deriving DecidableEq

def expected (value : String) : List Decl :=
  [⟨true, true, true, false, ["() -> " ++ value]⟩]

abbrev Row := Owner × (Bool × Bool) × (String × String)

def check (rows : List Row) (written : Owner → List Decl × List Decl) : Bool :=
  agrees rows && rows.all fun (owner, _, values) =>
    decide (written owner = (expected values.1, expected values.2))

theorem completeShape (rows : List Row) (written : Owner → List Decl × List Decl)
    (ok : check rows written = true) :
    ∀ owner ∈ owners, written owner =
      (expected (literal (bodies owner).1), expected (literal (bodies owner).2)) := by
  obtain ⟨h, shapes⟩ := Bool.and_eq_true_iff.mp ok
  intro owner mem
  have found := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).1 owner mem
  obtain ⟨⟨o, obs, vals⟩, member, eq⟩ := List.any_eq_true.mp found
  have same : o = owner := beq_iff_eq.mp eq
  subst o
  have valsEq := (agrees_sound rows h _ member).2
  change vals = (literal (bodies owner).1, literal (bodies owner).2) at valsEq
  subst vals
  exact of_decide_eq_true (List.all_eq_true.mp shapes _ member)

theorem observedShape (rows : List Row) (written : Owner → List Decl × List Decl)
    (ok : check rows written = true) :
    ∀ owner ∈ owners, ∃ values, (owner, bodies owner, values) ∈ rows ∧
      written owner = (expected (literal (bodies owner).1), expected (literal (bodies owner).2)) := by
  intro owner mem
  have h := (Bool.and_eq_true_iff.mp ok).1
  have found := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).1 owner mem
  obtain ⟨⟨o, obs, vals⟩, member, eq⟩ := List.any_eq_true.mp found
  have same : o = owner := beq_iff_eq.mp eq
  subst o
  have actual : obs = bodies owner := (agrees_sound rows h _ member).1
  subst obs
  exact ⟨vals, member, completeShape _ _ ok owner mem⟩

#print axioms observedShape
#print axioms completeShape
end Sigfactory.LiteralShape
