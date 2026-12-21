import DelegateWindow
namespace Sigfactory.ConditionalEdits
open ReflectionEdit DelegateWindow

-- Guards are pure and total. Branches see the state after prior writes.
inductive Program where
  | skip
  | write (e : Edit)
  | seq (first second : Program)
  | branch (test : State → Bool) (yes no : Program)

def effects : Program → List Edit
  | .skip => []
  | .write e => [e]
  | .seq x y | .branch _ x y => effects x ++ effects y

def log (s : State) : Program → List Edit
  | .skip => []
  | .write e => [e]
  | .seq x y =>
    let xs := log s x
    xs ++ log (xs.foldl applyEdit s) y
  | .branch test yes no => if test s then log s yes else log s no

theorem covered (p : Program) (s : State) : ∀ e ∈ log s p, e ∈ effects p := by
  induction p generalizing s with
  | skip => simp [log]
  | write => simp [log, effects]
  | seq x y hx hy =>
    intro e h
    simp only [log, List.mem_append] at h
    exact List.mem_append.mpr (h.imp (hx s e) (hy _ e))
  | branch t x y hx hy =>
    intro e h
    rw [log] at h
    split at h
    · exact List.mem_append.mpr (.inl (hx s e h))
    · exact List.mem_append.mpr (.inr (hy s e h))

theorem preserved (p : Program) (s : State) (ok : (effects p).all (safe s) = true) :
    ∀ pre post, log s p = pre ++ post →
      observe (true, s) = observe (true, pre.foldl applyEdit s) :=
  (recheck _ _).mp ((unordered _ _).mp ok _ (covered p s))

#print axioms preserved

-- Track one pure predicate of the fallback chain. None means unknown.
abbrev Test := List Lookup.Slot → Bool
def fact (t : Test) (s : State) := t s.fallbackSlots
def fits (t : Test) (b : Option Bool) (s : State) :=
  b = none ∨ b = some (fact t s)

inductive Tree where
  | skip
  | write (e : Edit)
  | seq (x y : Tree)
  | branch (yes no : Tree)

def compile (t : Test) : Tree → Program
  | .skip => .skip
  | .write e => .write e
  | .seq x y => .seq (compile t x) (compile t y)
  | .branch x y => .branch (fact t) (compile t x) (compile t y)

def transfer (t : Test) (b : Option Bool) : Edit → Option Bool
  | .replace s => some (fact t s)
  | .handlers hs => some (t hs)
  | .lookup _ => b

def mergeFact (a b : Option Bool) := if a = b then a else none

theorem mergeExact (a b : Option Bool) (v : Bool) :
    mergeFact a b = some v ↔ a = some v ∧ b = some v := by
  unfold mergeFact
  split <;> grind

theorem mergeFits {t s a b} (h : fits t a s ∨ fits t b s) :
    fits t (mergeFact a b) s := by
  unfold mergeFact
  split
  · grind
  · exact Or.inl rfl

def analyze (t : Test) (b : Option Bool) : Tree → Program × Option Bool
  | .skip => (.skip, b)
  | .write e => (.write e, transfer t b e)
  | .seq x y =>
    let a := analyze t b x
    let z := analyze t a.2 y
    (.seq a.1 z.1, z.2)
  | .branch x y =>
    match b with
    | some true => analyze t b x
    | some false => analyze t b y
    | none =>
      let yes := analyze t (some true) x
      let no := analyze t (some false) y
      (.branch (fact t) yes.1 no.1, mergeFact yes.2 no.2)

theorem correct (t : Test) (p : Tree) (b : Option Bool) (s : State) (h : fits t b s) :
    log s (analyze t b p).1 = log s (compile t p) ∧
    fits t (analyze t b p).2 ((log s (compile t p)).foldl applyEdit s) := by
  induction p generalizing b s with
  | skip => exact ⟨rfl, h⟩
  | write e =>
    refine ⟨rfl, ?_⟩
    cases e <;> first | exact h | exact Or.inr rfl
  | seq x y hx hy =>
    obtain ⟨ex, fx⟩ := hx b s h
    obtain ⟨ey, fy⟩ := hy _ _ fx
    simp only [analyze, compile, log, ex, ey, List.foldl_append]
    exact ⟨trivial, fy⟩
  | branch x y hx hy =>
    rcases h with rfl | rfl
    · cases e : fact t s
      · obtain ⟨ex, fx⟩ := hy (some false) s (.inr (congrArg some e.symm))
        simp only [analyze, compile, log, e, Bool.false_eq_true, ↓reduceIte]
        exact ⟨ex, mergeFits (.inr fx)⟩
      · obtain ⟨ex, fx⟩ := hx (some true) s (.inr (congrArg some e.symm))
        simp only [analyze, compile, log, e, ↓reduceIte]
        exact ⟨ex, mergeFits (.inl fx)⟩
    · cases e : fact t s
      · simpa [analyze, compile, log, e] using hy (some false) s (.inr (congrArg some e.symm))
      · simpa [analyze, compile, log, e] using hx (some true) s (.inr (congrArg some e.symm))

theorem refined (t p b s) (h : fits t b s)
    (ok : (effects (analyze t b p).1).all (safe s) = true) :
    check s (log s (compile t p)) = true := by
  rw [← (correct t p b s h).1]
  exact (unordered _ _).mp ok _ (covered _ _)

#print axioms refined
end Sigfactory.ConditionalEdits
