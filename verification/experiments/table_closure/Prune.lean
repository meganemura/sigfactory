import Closure

open Sigfactory.CoreRuby
namespace TableClosure

-- The names admitted at a call site are a static filter, separate from
-- whether dynamic lookup actually stays in the inventory.
structure Inventory where
  bodies : ClassId → MethodName → Expr → Prop
  localName : ClassId → MethodName → Prop

def Within (a b : Table) := ∀ m t, a m t → b m t

theorem weaken {a b L e t} (sub : Within a b) (checked : Checks a L e t) :
    Checks b L e t := by
  induction checked with
  | lit => exact .lit
  | write _ ih => exact .write ih
  | seq _ ih => exact .seq ih
  | branch _ _ left right => exact .branch left right
  | call h => exact .call (sub _ _ h)
  | ext h => exact .ext h

def scope (d : Inventory) (a : Table) (k : ClassId) : Table :=
  fun m t => d.localName k m ∧ a m t

def step (d : Inventory) (L : Contracts) (a : Table) : Table :=
  fun m t => a m t ∧ ∀ k e, d.bodies k m e → Checks (scope d a k) L e t

def prune (d : Inventory) (L : Contracts) (seed : Table) : Nat → Table
  | 0 => seed
  | n + 1 => step d L (prune d L seed n)

-- Removing a failed candidate cannot remove any row from any globally
-- checked subtable, even one supported by mutually recursive calls.
theorem upper_bound {d L seed a} (inside : Within a seed)
    (valid : Within a (step d L a)) (n : Nat) : Within a (prune d L seed n) := by
  induction n with
  | zero => exact inside
  | succ n prev =>
    intro m t row
    refine ⟨prev m t row, ?_⟩
    intro k e listed
    exact weaken (fun name ty h => ⟨h.1, prev name ty h.2⟩) ((valid m t row).2 k e listed)

theorem ceiling {d L seed a k e t} (inside : Within a seed)
    (valid : Within a (step d L a)) (checked : Checks (scope d a k) L e t) (n : Nat) :
    Checks (scope d (prune d L seed n) k) L e t :=
  weaken (fun m ty h => ⟨h.1, upper_bound inside valid n m ty h.2⟩) checked

-- Lookup must find a listed body, not just a method of the same name.
def Lookup (d : Inventory) (a : Table) (I : State → Prop) (lib : LibStep) (p : Program) :=
  ∀ s, I s → ∀ k m body t, s.methods k m = some body → a m t →
    d.bodies k m body ∧ Frame I lib p body

theorem all_results {d L a lib p I k e t i s u v spelling}
    (fixed : Within a (step d L a))
    (lookup : Lookup d a I lib p) (law : Library L lib)
    (row : Checks (scope d a k) L e t) (printed : render t = some spelling)
    (frame : Frame I lib p e) (initial : I s) (run : Eval lib p i e s u (.val v)) :
    accepts spelling v := by
  have includeLocal (owner) : Within (scope d a owner) a := fun _ _ h => h.2
  have closed : Closed a L I lib p := by
    intro state active owner name body ty found claimed
    obtain ⟨listed, effects⟩ := lookup _ active _ _ _ _ found claimed
    exact ⟨weaken (includeLocal owner) ((fixed _ _ claimed).2 _ _ listed), effects⟩
  exact emit (weaken (includeLocal k) row) printed closed law frame initial run

#print axioms ceiling
#print axioms all_results

namespace Shop

def inventory : Inventory :=
  ⟨fun k m body => k = "Shop" ∧ m = "price" ∧ body = price,
   fun k m => k = "Shop" ∧ m = "price"⟩

-- Exhibit all hypotheses together, including the nonempty fixed table,
-- actual dispatch, and three distinct external operations in the same run.
theorem table_witness :
    Within rows (step inventory contracts rows) ∧
    Lookup inventory rows stable external program ∧ Library contracts external ∧
    Frame stable external program order ∧ stable shop ∧
    Checks (scope inventory rows "Shop") contracts order .int ∧
    Eval external program 0 order shop (shop.writeIvar 0 "@total" (.int 7)) (.val (.int 7)) ∧
    ∀ u v, Eval external program 0 order shop u (.val v) → accepts "::Integer" v := by
  have fixed : Within rows (step inventory contracts rows) := by
    intro m t claimed
    refine ⟨claimed, ?_⟩
    intro k body listed
    rcases listed with ⟨_, _, rfl⟩
    exact .ext (.inl ⟨rfl, claimed.2⟩)
  have lookup : Lookup inventory rows stable external program := by
    intro s h k m body t found _
    rw [show s.methods = _ from h] at found
    dsimp only at found
    split at found
    · rename_i eq
      cases found
      exact ⟨⟨eq.1, eq.2, rfl⟩, by simp [Frame, price]⟩
    · contradiction
  have law : Library contracts external := by
    intro h s u v t step c
    rw [step.2]
    rcases c with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ <;> trivial
  have effects : Frame stable external program order := by
    simp only [Frame, order]
    refine ⟨fun _ _ _ _ => preserves, fun _ _ _ _ => preserves, ?_⟩
    intro i s a b u v vs w hr ha hb h
    cases hr
    cases ha
    cases hb
    exact h
  have check : Checks (scope inventory rows "Shop") contracts order .int :=
    .seq (.seq (.write (.call ⟨⟨rfl, rfl⟩, rfl, rfl⟩)))
  exact ⟨fixed, lookup, law, effects, rfl, check, witness.1,
    fun _ _ run => all_results (s := shop) fixed lookup law check rfl effects rfl run⟩

end Shop
#print axioms Shop.table_witness
end TableClosure
