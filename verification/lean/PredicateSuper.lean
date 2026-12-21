import PredicateLookup
namespace Sigfactory.PredicateSuper
open PredicateReads PredicateLookup SuperResult ControllerRenders CallerDecision

-- Lookup positions and terminal/fallback inputs have disjoint keys.
def store (slots : Store) (env : Env) : Store := fun k =>
  if k % 2 = 0 then slots (k / 2) else some (if truthy (env (k / 2)) then 1 else 0)

def program (body : Nat → Body) : List Nat → Program
  | [] => .stop
  | k :: ks => .read (2*k) fun v =>
    match slot (some v) with
    | .blocked => .stop
    | .miss => program body ks
    | .body id =>
      match body id with
      | .delegate => program body ks
      | .terminal i => .read (2*i+1) fun x => .result (x == 1)
      | .fallback i => .read (2*i+1) fun x =>
          if x == 1 then .result true else program body ks

def answer (s : Store) (p : Program) := (PredicateReads.run s p).map Prod.fst

theorem read (s : Store) (k : Nat) (f : Nat → Program) :
    answer s (.read k f) = (s k).bind (fun x => answer s (f x)) := by
  cases h : s k with
  | none => simp [answer, PredicateReads.run, h]
  | some v =>
    cases r : PredicateReads.run s (f v) <;> simp [answer, PredicateReads.run, h, r]

theorem correct (slots : Store) (env : Env) (body : Nat → Body) (ks : List Nat) :
    answer (store slots env) (program body ks) = decision body env (ks.map (slot ∘ slots)) := by
  have even (k : Nat) : store slots env (2*k) = slots k := by
    simp [store]
  have odd (k : Nat) : store slots env (2*k+1) = some (if truthy (env k) then 1 else 0) := by
    unfold store
    rw [show (2*k+1)%2 = 1 by omega, show (2*k+1)/2 = k by omega]
    rfl
  induction ks with
  | nil => rfl
  | cons k ks ih =>
    rw [program, read, even]
    cases h : slots k with
    | none => simp [h, slot, decision]
    | some v =>
      cases a : slot (some v) with
      | blocked => simp [h, a, decision]; rfl
      | miss => simp [h, a, decision, ih]
      | body id =>
        cases b : body id with
        | delegate => simp [h, a, b, decision, ih]
        | terminal i => cases t : truthy (env i) <;> simp [h, a, b, decision, read, odd, t] <;> rfl
        | fallback i => cases t : truthy (env i) <;> simp [h, a, b, decision, read, odd, t, ih] <;> rfl

theorem transfer (s t : Store) (old new : Env) (body : Nat → Body) (ks b keys)
    (before : PredicateReads.run (store s old) (program body ks) = some (b, keys))
    (same : ∀ k ∈ keys, store t new k = store s old k) :
    decision body new (ks.map (slot ∘ t)) = some b := by
  rw [← correct]
  unfold answer
  rw [stable _ _ _ _ _ before same]
  rfl

#print axioms correct
#print axioms transfer
end Sigfactory.PredicateSuper
