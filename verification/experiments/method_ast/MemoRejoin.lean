import MemoBranches

namespace MemoRejoin
open MemoBranches MemoIdentity MemoMutation MemoObservations

-- A done node transfers to a shared continuation. Guards are pure.
def finish (s : Side) (h : Heap) : Program → Heap
  | .done => h
  | .store w next => finish s (execute s h [w]) next
  | .test _ x p yes no =>
    if p (h (s x)) then finish s h yes else finish s h no

def Allowed (refs : List Read) : Event → Prop
  | .store w => w.1 ∈ refs
  | .load _ x => x ∈ refs

def agree (refs : List Read) (a b : Heap) :=
  (∀ x ∈ refs, a x.before = b x.afterEdit) ∧
  (∀ x ∈ refs, ∀ y ∈ refs, x.before = y.before ↔ x.afterEdit = y.afterEdit)

theorem step {refs a b} (ok : agree refs a b) {x : Read} (hx : x ∈ refs) (n : Nat) :
    agree refs (execute Read.before a [(x,n)]) (execute Read.afterEdit b [(x,n)]) := by
  refine ⟨?_, ok.2⟩
  intro y hy
  simp [execute, ok.2 x hx y hy, ok.1 y hy]

theorem silent {refs a b} (ok : agree refs a b) (es : List Event)
    (allowed : ∀ e ∈ es, Allowed refs e) :
    report a b [] es = [] := by
  rw [MemoObservations.exact]
  induction es generalizing a b with
  | nil => rfl
  | cons e es ih =>
    have h := allowed e (by simp)
    have tail := fun w hw => allowed w (List.mem_cons_of_mem e hw)
    cases e with
    | store w =>
      rcases w with ⟨x,n⟩
      exact ih (step ok h n) tail
    | load i x => simp [replay, ok.1 x h, ih ok tail]

-- For an unrestricted finite suffix over retained references, a single
-- read or a write followed by a read suffices to refute agreement.
theorem complete (refs : List Read) (a b : Heap)
    (small : ∀ es : List Event, es.length ≤ 2 → (∀ e ∈ es, Allowed refs e) →
      report a b [] es = []) : agree refs a b := by
  have values : ∀ x ∈ refs, a x.before = b x.afterEdit := by
    intro x hx
    have h := small [.load 0 x] (by simp) (by simp [Allowed, hx])
    by_cases ne : a x.before = b x.afterEdit
    · exact ne
    simp [report, value, latest, ne] at h
  refine ⟨values, ?_⟩
  intro x hx y hy
  have h := small [.store (x,a y.before + 1), .load 0 y] (by simp)
    (by simp [Allowed, hx, hy])
  by_cases l : x.before = y.before <;> by_cases r : x.afterEdit = y.afterEdit <;>
    simp [report, value, latest, l, r, ← values y hy] at h ⊢ <;> omega

theorem rejoin (refs : List Read) (a b : Heap) (prog : Program) :
    let left := finish Read.before a prog
    let right := finish Read.afterEdit b prog
    (∀ es, (∀ e ∈ es, Allowed refs e) → report left right [] es = []) ↔
      agree refs left right := by
  intro left right
  exact ⟨fun h => complete refs left right (fun es _ => h es), fun h => silent h⟩

def check (refs : List Read) (a b : Heap) :=
  refs.all fun x => a x.before == b x.afterEdit && refs.all fun y => !changed x y

theorem checked (refs a b) : check refs a b = true ↔ agree refs a b := by
  simp [check, agree, changed, List.all_eq_true, forall_and]

#print axioms rejoin
end MemoRejoin
