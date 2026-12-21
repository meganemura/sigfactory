import SelectorBound
import PublicForward

namespace Sigfactory.SelectorRoutes
open PublicForward SelectorBound PartialLookup Lookup

structure Evidence where
  entries : List Entry
  handlers : List (Option Slot)

def same (a b : Evidence) : Bool :=
  match certifyRoute a.entries a.handlers with
  | none => false
  | some r => decide (certifyRoute b.entries b.handlers = some r)

theorem exactSame (a b : Evidence) :
    same a b = true ↔ ∀ xs ys, Fits a.handlers xs → Fits b.handlers ys →
      route a.entries xs = route b.entries ys := by
  constructor
  · unfold same
    cases h : certifyRoute a.entries a.handlers with
    | none => simp
    | some r =>
      intro ok xs ys x y
      exact ((routeComplete _ _ _).mp h xs x).trans
        (((routeComplete _ _ _).mp (of_decide_eq_true ok) ys y).symm)
  · intro eq
    obtain ⟨xs, x⟩ := fillable a.handlers
    obtain ⟨ys, y⟩ := fillable b.handlers
    have ha := (routeComplete a.entries a.handlers (route b.entries ys)).mpr
      (fun zs z => eq zs ys z y)
    have hb := (routeComplete b.entries b.handlers (route b.entries ys)).mpr
      (fun zs z => (eq xs zs x z).symm.trans (eq xs ys x y))
    simp [same, ha, hb]

-- A path must pin the primitive and supply a finite bound.
def names (pin : Nat) (p : Path) : Option (List String) :=
  if SendLookup.classify pin p.lookup == .primitive then
    (p.entry.orElse fun _ => p.guard).map (fun ns => ns.filter (keepName pin p))
  else none

theorem covered (pin p ns) (ok : names pin p = some ns) (n : String) :
    n ∈ ns ↔ possible pin p n := by
  rw [← SelectorBound.exact]
  unfold names at ok
  split at ok
  · rename_i h
    have hp := eq_of_beq h
    cases p with
    | mk e g l =>
      cases e <;> cases g <;>
        simp [Option.orElse, keepName, hp, allows] at ok ⊢ <;>
        subst ns <;> simp [keepName, hp, allows]
  · contradiction

abbrev Table := String → Option Evidence

def comparePath (pin : Nat) (p : Path) (a b : Table) : Bool :=
  match names pin p with
  | none => false
  | some ns => !ns.isEmpty && ns.all fun n =>
    match a n, b n with
    | some x, some y => same x y
    | _, _ => false

theorem preserved (pin p a b) (ok : comparePath pin p a b = true)
    (n) (allowed : possible pin p n) :
    ∃ x y, a n = some x ∧ b n = some y ∧
      ∀ xs ys, Fits x.handlers xs → Fits y.handlers ys →
        route x.entries xs = route y.entries ys := by
  unfold comparePath at ok
  cases h : names pin p with
  | none => simp [h] at ok
  | some ns =>
    rw [h] at ok
    have hit := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 n
      ((covered pin p ns h n).mpr allowed)
    cases ha : a n <;> cases hb : b n <;> simp [ha, hb, exactSame] at hit ⊢
    exact hit

#print axioms preserved
end Sigfactory.SelectorRoutes
