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

-- These edits overwrite whole components. A relative edit (e.g. pop a
-- lookup layer) need not respect this equivalence.
theorem congruent (s t : State) (eq : key s = key t) (e : Edit) :
    safe s e = safe t e := by
  have r := congrArg Prod.snd eq
  change route s.entries s.fallbackSlots = route t.entries t.fallbackSlots at r
  cases e with
  | replace => simp [safe, eq]
  | lookup es =>
    cases a : direct s.entries <;> cases b : direct t.entries <;>
      simp [route, a, b] at r <;> simp [safe, a, b, r]
  | handlers hs =>
    cases a : direct s.entries <;> cases b : direct t.entries <;>
      simp [route, a, b] at r <;> simp [safe, a, b, r]

theorem unordered (s : State) (pool : List Edit) :
    pool.all (safe s) = true ↔
      ∀ es : List Edit, (∀ e ∈ es, e ∈ pool) → check s es = true := by
  rw [List.all_eq_true]
  constructor
  · intro all es
    induction es generalizing s with
    | nil => intros; rfl
    | cons e tail ih =>
      intro sub
      have ok := all e (sub e (by simp))
      rw [check, ok, Bool.true_and]
      apply ih
      · intro x hx
        rw [← congruent s _ ((exactEdit s e).mp ok) x]
        exact all x hx
      · exact fun x hx => sub x (List.mem_cons_of_mem _ hx)
  · intro all e he
    simpa [check] using all [e] (by simpa)

#print axioms unordered

-- A state-dependent operation is admissible if its possible effects
-- are covered at every state with the original observation.
theorem bounded (s : State) (pool : List Edit) (ok : pool.all (safe s) = true)
    (ops : List (State → Edit))
    (cover : ∀ op ∈ ops, ∀ t, key s = key t → op t ∈ pool) :
    key s = key (ops.foldl (fun t op => applyEdit t (op t)) s) := by
  induction ops generalizing s with
  | nil => rfl
  | cons op ops ih =>
    have hit := List.all_eq_true.mp ok (op s) (cover op (by simp) s rfl)
    have eq := (exactEdit _ _).mp hit
    rw [List.foldl_cons]
    refine eq.trans (ih _ ?_ ?_)
    · apply List.all_eq_true.mpr
      intro e he
      rw [← congruent _ _ eq e]
      exact List.all_eq_true.mp ok _ he
    · exact fun f hf t ht => cover f (List.mem_cons_of_mem _ hf) t (eq.trans ht)

#print axioms bounded
end Sigfactory.DelegateWindow
