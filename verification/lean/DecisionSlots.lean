import DecisionInventory
namespace Sigfactory.DecisionSlots
open DecisionInventory

-- none identifies the sole positional argument, some n a named keyword.
abbrev Slot := Option Nat
abbrev Origin := Slot × Nat × Nat
def stamp (slot : Slot) (site source : Nat) (alt : Bool) : Origin :=
  (slot, code site alt, source)

theorem identity (a b : Slot) (i j x y : Nat) (p q : Bool) :
    stamp a i x p = stamp b j y q ↔ a = b ∧ i = j ∧ p = q ∧ x = y := by
  simp [stamp, unique, and_assoc]

-- Distinct local targets and already evaluated parallel RHS values.
def bind {A : Type} (xs : List Nat) (vs : List A) (name : Nat) :=
  (xs.zip vs).lookup name

theorem position {A : Type} (xs : List Nat) (vs : List A)
    (distinct : xs.Nodup) (size : xs.length = vs.length)
    (i name : Nat) (atName : xs[i]? = some name) :
    bind xs vs name = vs[i]? := by
  unfold bind
  induction xs generalizing vs i with
  | nil => simp at atName
  | cons x xs ih =>
    cases vs with
    | nil => simp at size
    | cons v vs =>
      simp at distinct size
      cases i with
      | zero =>
        simp at atName
        subst name
        simp
      | succ i =>
        simp at atName
        have ne : name ≠ x := by
          intro eq
          exact distinct.1 (eq ▸ List.mem_of_getElem? atName)
        have diff : (name == x) = false := by simp [ne]
        simp [List.lookup, diff, ih vs distinct.2 size i atName]

structure Row where
  slot : Slot
  site : Nat
  source : Nat
  mayNil : Bool

def origins (rs : List Row) :=
  rs.flatMap fun r => stamp r.slot r.site r.source false ::
    (if r.mayNil then [stamp r.slot r.site r.source true] else [])

def audit (rs : List Row) (received : List Origin) (proofs : Nat → List Nat)
    (g : List RecordClosure.Rule) :=
  decide (rs.map Row.site).Nodup && (origins rs == received) &&
    DecisionInventory.audit (rs.map fun r => (r.site,r.mayNil)) (received.map Prod.snd |>.map Prod.fst) proofs g

theorem originRequired (rs received proofs g) (ok : audit rs received proofs g = true)
    (r : Row) (seen : r ∈ rs) (b : Bool) (possible : b = true → r.mayNil = true) :
    stamp r.slot r.site r.source b ∈ received ∧
    ∃ n ∈ proofs (code r.site b), RecordClosure.Proven g n := by
  simp only [audit, Bool.and_eq_true, beq_iff_eq] at ok
  constructor
  · rw [← ok.1.2]
    apply List.mem_flatMap.mpr
    refine ⟨r, seen, ?_⟩
    cases b <;> simp_all
  · exact (required _ _ _ _ ok.2 _ _ _ (List.mem_map_of_mem seen) possible).2

#print axioms identity
#print axioms position
#print axioms originRequired
end Sigfactory.DecisionSlots
