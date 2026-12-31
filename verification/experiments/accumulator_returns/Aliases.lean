import Std

namespace Basket

-- A resolved reference names an array. True marks a valid element.
abbrev Store := Nat → List Bool

inductive Edit where
  | push (valid : Bool)
  | clear

structure Write where
  target : Nat
  edit : Edit

def applyEdit (e : Edit) (xs : List Bool) : List Bool :=
  match e with
  | .push b => xs ++ [b]
  | .clear => []

def execute (store : Store) (w : Write) : Store :=
  fun i => if i = w.target then applyEdit w.edit (store i) else store i

def check (i : Nat) (ok : Bool) (w : Write) : Bool :=
  if i = w.target then
    match w.edit with
    | .push b => ok && b
    | .clear => true
  else ok

theorem update (i : Nat) (store : Store) (w : Write) :
    (execute store w i).all id = check i ((store i).all id) w := by
  rcases w with ⟨target, edit⟩
  cases edit <;> by_cases h : i = target <;> simp [execute, applyEdit, check, h]

theorem exact_check (i : Nat) (store : Store) (writes : List Write) :
    (writes.foldl execute store i).all id =
    writes.foldl (check i) ((store i).all id) := by
  induction writes generalizing store with
  | nil => rfl
  | cons w ws ih =>
    rw [List.foldl_cons, List.foldl_cons, ih, update]

example : check 0 true ⟨0, .push false⟩ ≠ check 0 true ⟨1, .push false⟩ := by
  decide

-- A copy is private: the program cannot assign it back to the basket.
-- Ignore its contents while retaining whether the secondary name shares.
inductive Op where
  | share
  | copy
  | direct (e : Edit)
  | indirect (e : Edit)
  | stop

structure Model where
  basket : List Bool
  privateCopy : Option (List Bool)

def run : List Op → Model → List Bool
  | [], m | .stop :: _, m => m.basket
  | .share :: rest, m => run rest { m with privateCopy := none }
  | .copy :: rest, m => run rest { m with privateCopy := some m.basket }
  | .direct e :: rest, m => run rest { m with basket := applyEdit e m.basket }
  | .indirect e :: rest, m =>
    match m.privateCopy with
    | none => run rest { m with basket := applyEdit e m.basket }
    | some xs => run rest { m with privateCopy := some (applyEdit e xs) }

def predict : List Op → Bool → Bool → Bool
  | [], _, valid | .stop :: _, _, valid => valid
  | .share :: rest, _, valid => predict rest true valid
  | .copy :: rest, _, valid => predict rest false valid
  | .direct e :: rest, shared, valid => predict rest shared (check 0 valid ⟨0, e⟩)
  | .indirect e :: rest, shared, valid =>
    predict rest shared (if shared then check 0 valid ⟨0, e⟩ else valid)

theorem resolve (ops : List Op) (m : Model) :
    (run ops m).all id = predict ops m.privateCopy.isNone (m.basket.all id) := by
  induction ops generalizing m with
  | nil => rfl
  | cons op rest ih =>
    rcases m with ⟨basket, copy⟩
    cases op with
    | direct e | indirect e =>
      cases copy <;> cases e <;> simp [run, predict, ih, check, applyEdit]
    | _ => simp [run, predict, ih]

end Basket
