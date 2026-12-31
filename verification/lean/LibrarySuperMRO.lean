/-
  When a concern/module `M` appears ahead of a library owner `L` in a class's
  ancestor chain and defines method `m`:
  1. If the signatures declare `M`'s method, direct lookup on the class finds
     `M` (or an even earlier owner), never `L`.
  2. `super` inside `M` searches strictly after `M` and finds `L` when nothing
     between `M` and `L` defines `m`.
  3. If the signatures omit `M`'s method, direct lookup falls through to `L`
     (counterexample showing why `M` must be listed in the signatures).

  Formalizes bullet 4 of `docs/open-questions/results-of-library-supers.md`.
-/

namespace Sigfactory.LibrarySuperMRO

variable {Owner Sig : Type}

/-- Method lookup along an ancestor chain (first owner with a declared signature wins). -/
def lookup (sigOf : Owner → Option Sig) : List Owner → Option (Owner × Sig)
  | [] => none
  | o :: rest =>
    match sigOf o with
    | some s => some (o, s)
    | none => lookup sigOf rest

theorem lookup_append_some (sigOf : Owner → Option Sig) (xs ys : List Owner)
    (h : ∃ x ∈ xs, (sigOf x).isSome = true) :
    lookup sigOf (xs ++ ys) = lookup sigOf xs := by
  induction xs with
  | nil =>
    rcases h with ⟨x, hx, _⟩
    cases hx
  | cons o rest ih =>
    simp only [List.cons_append, lookup]
    cases hSig : sigOf o with
    | some s => rfl
    | none =>
      apply ih
      rcases h with ⟨x, hx, hSome⟩
      simp only [List.mem_cons] at hx
      cases hx with
      | inl eq =>
        subst eq
        simp [hSig] at hSome
      | inr later => exact ⟨x, later, hSome⟩

theorem lookup_append_none (sigOf : Owner → Option Sig) (xs ys : List Owner)
    (h : ∀ x ∈ xs, sigOf x = none) :
    lookup sigOf (xs ++ ys) = lookup sigOf ys := by
  induction xs with
  | nil => rfl
  | cons o rest ih =>
    simp only [List.cons_append, lookup]
    rw [h o (by simp)]
    exact ih (fun x hx => h x (by simp [hx]))

/-- **Direct lookup never reaches `L` when `M` is declared ahead of `L`.** -/
theorem direct_lookup_ignores_library
    (sigOf : Owner → Option Sig)
    (before between after : List Owner) (M L : Owner) (sM : Sig)
    (hM : sigOf M = some sM) :
    lookup sigOf (before ++ M :: between ++ L :: after) =
      lookup sigOf (before ++ [M]) := by
  have h : ∃ x ∈ before ++ [M], (sigOf x).isSome = true :=
    ⟨M, by simp, by simp [hM]⟩
  have eq1 : before ++ M :: between ++ L :: after = (before ++ [M]) ++ (between ++ L :: after) := by
    simp [List.append_assoc]
  rw [eq1]
  exact lookup_append_some sigOf (before ++ [M]) (between ++ L :: after) h

/-- **`super` inside `M` finds `L` when nothing between `M` and `L` defines the method.** -/
theorem super_from_module_finds_library
    (sigOf : Owner → Option Sig)
    (between after : List Owner) (L : Owner) (sL : Sig)
    (hBetween : ∀ x ∈ between, sigOf x = none)
    (hL : sigOf L = some sL) :
    lookup sigOf (between ++ L :: after) = some (L, sL) := by
  rw [lookup_append_none sigOf between (L :: after) hBetween]
  simp [lookup, hL]

/-- **Counterexample: omitting `M` from the signatures exposes `L` to direct callers.** -/
theorem unlisted_module_exposes_library :
    ∃ (sigOf : Nat → Option Nat),
      sigOf 1 = none ∧ sigOf 2 = some 42 ∧
      lookup sigOf [1, 2] = some (2, 42) :=
  ⟨fun o => if o == 2 then some 42 else none, rfl, rfl, rfl⟩

end Sigfactory.LibrarySuperMRO
