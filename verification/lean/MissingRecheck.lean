import MissingBinding

namespace Sigfactory.MissingRecheck
open SendLookup MissingBinding NewBinding Lookup PartialLookup

-- Pins identify effective definitions, not owner names. Evidence for
-- the argument transform and target signature belongs to these pins.
-- A new direct definition can bypass both pinned methods.
def absent : Snapshot → Bool
  | [] => true
  | some .blocked :: _ => true
  | some .miss :: rest => absent rest
  | _ => false

theorem noWinner (xs : Snapshot) :
    absent xs = true ↔ ∀ ys, Fits xs ys → resolve ys = none := by
  constructor
  · intro ok ys fit
    induction fit with
    | nil => rfl
    | hole => contradiction
    | known slot _ ih =>
      cases slot with
      | miss => exact ih ok
      | blocked => rfl
      | body => contradiction
  · intro all
    induction xs with
    | nil => rfl
    | cons x xs ih =>
      obtain ⟨ys,fit⟩ := fillable xs
      cases x with
      | none => cases all _ (.hole (.body 0) fit)
      | some slot =>
        cases slot with
        | blocked => rfl
        | body id => cases all _ (.known (.body id) fit)
        | miss => exact ih (fun zs h => all (.miss :: zs) (.known .miss h))

structure Route where
  original : Snapshot
  handler : Snapshot
  target : Snapshot
  count : Nat
  tail : Tail

def reject (hp tp : Nat) (s : Shape) (k : Keywords) (r : Route) :=
  absent r.original && classify hp r.handler == .primitive &&
  classify tp r.target == .primitive &&
  !MissingBinding.keep r.count r.tail s k

def justified (hp tp : Nat) (s : Shape) (k : Keywords) (r : Route) :=
  (∀ ys, Fits r.original ys → resolve ys = none) ∧
  (∀ ys, Fits r.handler ys → resolve ys = some hp) ∧
  (∀ ys, Fits r.target ys → resolve ys = some tp) ∧
  ¬ possible r.count r.tail s k

theorem exact (hp tp s k r) : reject hp tp s k r = true ↔ justified hp tp s k r := by
  simp [reject, justified, ← noWinner, ← precise, ← MissingBinding.exact, and_assoc]

-- A previously unknown tail can be refined without repeating the
-- binding check if the count and definition evidence still hold.
theorem refineTail (hp tp s k) (r : Route)
    (old : reject hp tp s k {r with tail := .unknown} = true) :
    reject hp tp s k r = true := by
  rw [exact] at old ⊢
  refine ⟨old.1, old.2.1, old.2.2.1, ?_⟩
  intro hit
  apply old.2.2.2
  cases r with
  | mk orig h t n tail =>
    cases n with
    | zero => exact hit
    | succ m =>
      cases tail with
      | unknown => exact hit
      | plain => exact .inl hit
      | flagged keys =>
        exact (MissingBinding.exact _ _ _ _).mp
          (flaggedIncluded m s k keys ((MissingBinding.exact _ _ _ _).mpr hit))

def reusable (hp tp : Nat) (s : Shape) (k : Keywords) (routes : List Route) :=
  !routes.isEmpty && routes.all (reject hp tp s k)

theorem invalidate (hp tp s k routes) (r : Route) (seen : r ∈ routes)
    (os hs ts : List Slot) (o : Fits r.original os) (h : Fits r.handler hs) (t : Fits r.target ts)
    (changed : resolve os ≠ none ∨ resolve hs ≠ some hp ∨ resolve ts ≠ some tp ∨ possible r.count r.tail s k) :
    reusable hp tp s k routes = false := by
  cases ok : reusable hp tp s k routes with
  | false => rfl
  | true =>
    have all := (Bool.and_eq_true_iff.mp ok).2
    obtain ⟨z,a,b,c⟩ := (exact _ _ _ _ _).mp (List.all_eq_true.mp all r seen)
    simp [z os o, a hs h, b ts t, c] at changed

#print axioms exact
#print axioms refineTail
#print axioms invalidate
end Sigfactory.MissingRecheck
