import KeywordEffects

namespace Sigfactory.KeywordFootprint
open KeywordEffects

-- Roots include closure captures, receiver and ambient state.
-- Edges overapproximate references available during the entire call.
inductive Reach (roots : List Nat) (edges : List (Nat × Nat)) : Nat → Prop where
  | root {i} : i ∈ roots → Reach roots edges i
  | follow {i j} : Reach roots edges i → (i,j) ∈ edges → Reach roots edges j

def isolated (roots : List Nat) (edges : List (Nat × Nat)) (region : List Nat) (obj : Nat) :=
  !region.contains obj && roots.all region.contains &&
  edges.all (fun (i,j) => !region.contains i || region.contains j)

theorem outside {roots edges region obj} (ok : isolated roots edges region obj = true)
    {i} (r : Reach roots edges i) : i ≠ obj := by
  simp [isolated, List.all_eq_true] at ok
  have inside : i ∈ region := by
    induction r with
    | root h => exact ok.1.2 _ h
    | follow _ edge ih => exact (ok.2 _ _ edge).resolve_left (fun neg => neg ih)
  intro e
  exact ok.1.1 (e ▸ inside)

def confined (roots : List Nat) (edges : List (Nat × Nat)) : Event → Prop
  | .write i _ _ => Reach roots edges i
  | .havoc => False

theorem stable {roots edges region obj} (ok : isolated roots edges region obj = true)
    (key start xs) (bounded : ∀ e ∈ xs, confined roots edges e) :
    must obj key start xs = start := by
  induction xs with
  | nil => rfl
  | cons e es ih =>
    have tail := ih (fun x h => bounded x (List.mem_cons_of_mem _ h))
    have head := bounded e (by simp)
    cases e with
    | havoc => contradiction
    | write i k b =>
      have away : i ≠ obj := outside ok head
      change update obj key (must obj key start es) (.write i k b) = start
      simp [update, tail, Ne.symm away]

#print axioms stable
end Sigfactory.KeywordFootprint

namespace Sigfactory.KeywordFootprint
open KeywordEffects

-- The key starts present. A read may occur between any two effects.
def safeThroughout (obj key : Nat) (xs : List Event) :=
  xs.all (update obj key true)

theorem everyRead (obj key xs) :
    safeThroughout obj key xs = true ↔
      ∀ later earlier : List Event, xs = later ++ earlier →
        ∀ entries : Defaults.Named, Possible obj key true earlier (entries.lookup key).isSome →
          KeywordRead.read false (some entries) key = KeywordRead.read true (some entries) key := by
  simp only [← afterWrites]
  constructor
  · intro ok later earlier eq
    subst xs
    simp only [safeThroughout, List.all_append, Bool.and_eq_true] at ok
    have h := ok.2
    clear ok
    induction earlier with
    | nil => rfl
    | cons e es ih =>
      simp only [List.all_cons, Bool.and_eq_true] at h
      change update obj key (must obj key true es) e = true
      rw [ih h.2]
      exact h.1
  · intro h
    induction xs with
    | nil => rfl
    | cons e es ih =>
      have tail := fun later earlier (eq : es = later ++ earlier) =>
        h (e :: later) earlier (by simp [eq])
      have head : update obj key (must obj key true es) e = true := h [] (e :: es) rfl
      rw [tail [] es rfl] at head
      exact Bool.and_eq_true_iff.mpr ⟨head, ih tail⟩

#print axioms everyRead
end Sigfactory.KeywordFootprint
