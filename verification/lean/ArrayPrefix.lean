import ArrayWrites
namespace Sigfactory.ArrayPrefix
open ArrayWrites

-- Open means an arbitrary suffix. After clear the entire array is known.
structure View where
  known : List Nat
  closed : Bool
  deriving Repr

def represents (v : View) (xs : List Nat) : Prop :=
  ∃ tail, xs = v.known ++ tail ∧ (v.closed = true → tail = [])

def advance (v : View) (op : Op) : View :=
  if v.closed then ⟨update v.known op, true⟩ else
    match op with
    | .clear => ⟨[], true⟩
    | .shift => ⟨v.known.drop 1, false⟩
    | .push _ => v
    | .put i t => if i ≤ v.known.length then ⟨update v.known (.put i t), false⟩ else v

theorem sound (v : View) (xs : List Nat) (op : Op) (h : represents v xs) :
    represents (advance v op) (update xs op) := by
  obtain ⟨tail, rfl, fixed⟩ := h
  cases c : v.closed with
  | true => simp [advance, c, fixed c, represents]
  | false =>
    cases op with
    | clear => simp [advance, c, represents, update]
    | push t => exact ⟨tail ++ [t], by simp [advance, c, update], by simp [advance,c]⟩
    | shift =>
      cases k : v.known with
      | nil => simp [advance, c, represents, update, k]
      | cons x rest => exact ⟨tail, by simp [advance,c,k,update], by simp [advance,c]⟩
    | put i t =>
      by_cases hi : i ≤ v.known.length
      · refine ⟨tail.drop (i+1-v.known.length), ?_, by simp [advance,c,hi]⟩
        simp [advance,c,hi,update,List.take_append,List.drop_append,
          Nat.sub_eq_zero_of_le hi, Nat.sub_eq_zero_of_le (show i ≤ v.known.length + tail.length by omega)]
      · refine ⟨tail.take (i-v.known.length) ++ List.replicate (i-(v.known.length + tail.length)) 0 ++
          t :: (v.known ++ tail).drop (i+1), ?_, by simp [advance,c,hi]⟩
        simp [advance,c,hi,update,List.take_append,List.take_of_length_le (show v.known.length ≤ i by omega)]

-- none is unknown, some 0 is Ruby nil (including out-of-bounds).
def read (v : View) (i : Nat) : Option Nat :=
  if v.closed then some (v.known[i]?.getD 0) else v.known[i]?

def replay (id : Nat) (v : View) : List Event → View
  | [] => v
  | e :: es => replay id (if e.1 = id then advance v e.2 else v) es

theorem replay_sound (id : Nat) (v : View) (xs : List Nat) (events : List Event)
    (h : represents v xs) :
    represents (replay id v events) (events.foldl (step id) xs) := by
  induction events generalizing v xs with
  | nil => exact h
  | cons e es ih =>
    rw [replay, List.foldl_cons, step]
    apply ih
    split
    · exact sound _ _ _ h
    · exact h

theorem result (id : Nat) (left right : List Nat) (events : List Event) (i t : Nat)
    (ok : read (replay id ⟨left,false⟩ events) i = some t) :
    ((events.foldl (step id) (left ++ right))[i]?).getD 0 = t := by
  obtain ⟨tail, eq, fixed⟩ := replay_sound id ⟨left,false⟩ (left ++ right) events
    ⟨right,rfl,by simp⟩
  rw [eq]
  unfold read at ok
  split at ok
  · rename_i h
    simpa [fixed h] using Option.some.inj ok
  · rw [List.getElem?_append_left (List.getElem?_eq_some_iff.mp ok).choose, ok]
    rfl

#print axioms result
-- Without edits, known-prefix membership is also necessary.
theorem boundary (left : List Nat) (i : Nat) :
    (∃ t, ∀ right : List Nat, (left ++ right)[i]?.getD 0 = t) ↔ i < left.length := by
  constructor
  · rintro ⟨t, fixed⟩
    apply Nat.lt_of_not_ge
    intro h
    have le : left.length ≤ i := by omega
    have a := fixed []
    simp [List.getElem?_eq_none le] at a
    have b := fixed (List.replicate (i+1) 1)
    rw [List.getElem?_append_right le] at b
    have lt : i - left.length < i + 1 := by omega
    simp [lt] at b
    omega
  · intro lt
    exact ⟨left[i], fun right => by simp [List.getElem?_append_left lt, lt]⟩

#print axioms boundary
end Sigfactory.ArrayPrefix
