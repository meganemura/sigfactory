import PartialLookup
namespace Sigfactory.PrefixInventory
open Lookup PartialLookup

-- Each row concerns one selector in one added layer. A method can be
-- public, protected or private. Missing undef evidence stays unknown.
structure Row where
  listed : Bool
  undefinedHere : Option Bool

def absent (r : Row) := !r.listed && r.undefinedHere == some false

-- A listed entry need not give the actual body (e.g. a visibility
-- change). Only definitive absence is used for this certificate.
def observe (r : Row) : Option Slot :=
  if absent r then some .miss else none

theorem allMiss (rows : List Row) (actual : List Slot)
    (fit : Fits (rows.map observe) actual)
    (ok : rows.all absent = true) :
    ∀ suffix, resolve (actual ++ suffix) = resolve suffix := by
  induction rows generalizing actual with
  | nil =>
    cases fit
    intro; rfl
  | cons r rest ih =>
    obtain ⟨a,b⟩ := List.all_eq_true.mp ok |> fun h =>
      And.intro (h r (by simp)) (List.all_eq_true.mpr (fun x m => h x (List.mem_cons_of_mem _ m)))
    simp only [List.map_cons, observe, a, ite_true] at fit
    cases fit with
    | known _ f => intro suffix; exact ih _ f b suffix

theorem necessary (rows : List Row)
    (universal : ∀ actual, Fits (rows.map observe) actual →
      ∀ suffix, resolve (actual ++ suffix) = resolve suffix) :
    rows.all absent = true := by
  induction rows with
  | nil => rfl
  | cons r rest ih =>
    cases a : absent r with
    | false =>
      obtain ⟨xs,f⟩ := fillable (rest.map observe)
      have fit : Fits ((r::rest).map observe) (.blocked :: xs) := by
        simp only [List.map_cons, observe, a, Bool.false_eq_true, ↓reduceIte]
        exact .hole _ f
      have h := universal _ fit [.body 0]
      contradiction
    | true =>
      simp only [List.all_cons, a, Bool.true_and]
      apply ih
      intro xs f suffix
      have fit : Fits ((r::rest).map observe) (.miss :: xs) := by
        rw [List.map_cons, show observe r = some .miss by simp [observe,a]]
        exact .known _ f
      exact universal _ fit suffix

#print axioms allMiss
#print axioms necessary
end Sigfactory.PrefixInventory
