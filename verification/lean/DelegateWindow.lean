import ReflectionEdit
namespace Sigfactory.DelegateWindow
open ReflectionEdit PublicForward Lookup

-- One fixed selector. The receiver denotes the value returned by the
-- reader. Replacement includes all lookup evidence for the new value.
inductive Edit where
  | replace (next : State)
  | lookup (entries : List Entry)
  | handlers (slots : List Slot)

def applyEdit (s : State) : Edit → State
  | .replace next => next
  | .lookup es => { s with entries := es }
  | .handlers hs => { s with fallbackSlots := hs }

def key (s : State) := (s.receiver, route s.entries s.fallbackSlots)

def safe (s : State) : Edit → Bool
  | .replace next => decide (key s = key next)
  | .lookup es => decide (direct s.entries = direct es)
  | .handlers hs => (direct s.entries).isSome ||
      decide (resolve s.fallbackSlots = resolve hs)

theorem exactEdit (s : State) (e : Edit) :
    safe s e = true ↔ key s = key (applyEdit s e) := by
  cases e with
  | replace => simp [safe, applyEdit]
  | lookup es =>
    cases h : direct s.entries <;> cases k : direct es <;>
      simp [safe, key, route, applyEdit, h, k]
  | handlers hs =>
    cases h : direct s.entries <;> simp [safe, key, route, applyEdit, h]

def check (s : State) : List Edit → Bool
  | [] => true
  | e :: es => safe s e && check (applyEdit s e) es

theorem everyRead (s : State) (es : List Edit) :
    check s es = true ↔ ∀ pre post, es = pre ++ post →
      key s = key (pre.foldl applyEdit s) := by
  induction es generalizing s with
  | nil => simp [check]
  | cons e es ih =>
    rw [check, Bool.and_eq_true_iff, exactEdit, ih]
    constructor
    · rintro ⟨h,tail⟩ (_ | ⟨x, xs⟩) post eq
      · rfl
      · simp only [List.cons_append, List.cons.injEq] at eq
        rw [← eq.1]
        exact h.trans (tail _ _ eq.2)
    · intro all
      have h := all [e] es rfl
      refine ⟨h, fun pre post eq => h.symm.trans ?_⟩
      exact all (e :: pre) post (by simp [eq])

#print axioms everyRead

theorem positive (s t : State) :
    observe (true, s) = observe (true, t) ↔ key s = key t := by
  rw [ReflectionEdit.reuse]; simp [key]

theorem recheck (s : State) (es : List Edit) :
    check s es = true ↔ ∀ pre post, es = pre ++ post →
      observe (true, s) = observe (true, pre.foldl applyEdit s) := by
  simp only [everyRead, positive]

#print axioms recheck
end Sigfactory.DelegateWindow
