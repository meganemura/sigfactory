-- One constant name. The caller supplies the actual lookup path at each read.
namespace LiteralRead
abbrev Store := Nat → Option String
-- None removes a binding. Tags describe nominal classes only.
abbrev Edit := Nat × Option String
def run (s : Store) : List Edit → Store
  | [] => s
  | (k,v)::es => run (fun i => if i = k then v else s i) es

def lookup (s : Store) : List Nat → Option String
  | [] => none
  | i::rest => match s i with
    | none => lookup s rest
    | some t => some t

theorem untouched (s : Store) (i : Nat) (es : List Edit)
    (h : ∀ e ∈ es, i ≠ e.1) : run s es i = s i := by
  induction es generalizing s with
  | nil => rfl
  | cons e es ih =>
    rw [run, ih _ (fun x hx => h x (by simp [hx]))]
    exact ite_eq_right (h e (by simp))

theorem read (s : Store) (owner : Nat) (tag : String)
    (pre post : List Nat) (es : List Edit)
    (miss : ∀ i ∈ pre, s i = none)
    (safe : ∀ e ∈ es, e.1 ∉ owner :: pre) :
    lookup (run s ((owner,some tag)::es)) (pre ++ owner::post) = some tag := by
  induction pre with
  | nil =>
    have h := untouched (fun i => if i = owner then some tag else s i) owner es
      (fun e he eq => safe e he (by simp [eq]))
    simp [lookup, run, h]
  | cons i pre ih =>
    by_cases eq : i = owner
    · subst i
      have h := untouched (fun j => if j = owner then some tag else s j) owner es
        (fun e he heq => safe e he (by simp [heq]))
      simp [lookup, run, h]
    · have h := untouched (fun j => if j = owner then some tag else s j) i es
        (fun e he heq => safe e he (by simp [heq]))
      have next := ih (fun j hj => miss j (by simp [hj]))
        (fun e he hm => safe e he (by simp at hm ⊢; grind))
      simp only [List.cons_append, lookup, run, h, ite_eq_right eq, miss i (by simp)]
      exact next
#print axioms read
end LiteralRead
open LiteralRead
def base : Store := fun i => if i = 1 then some "String" else none
#guard lookup base [0,1] == some "String"
#guard lookup (run base [(0,some "Integer")]) [0,1] == some "Integer"
#guard lookup (run base [(0,some "Integer"),(0,none)]) [0,1] == some "String"
#guard lookup (run base [(0,some "Integer"),(2,some "Symbol")]) [2,0,1] == some "Symbol"
