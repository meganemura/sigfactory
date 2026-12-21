import GuardedSuper

namespace Sigfactory.SuperPrefixFrame
open ControllerRenders SuperResult ExecutedSuper PartialLookup PartialSuper LookupPair

-- Exactly one position is forwarded. The path starts after the current
-- occurrence. The write models no callbacks or concurrent changes.
structure Frame where
  arg : Value
  fields : Env
  parent : Path
  frozen : Bool

def store (s : Frame) (field text : Nat) : Option Frame :=
  if s.frozen then none else
    some {s with fields := fun i => if i == field then .string text else s.fields i}

def env (s : Frame) : Env
  | 0 => s.arg
  | k + 1 => s.fields k

theorem entered (s : Frame) (k v : Nat) (out : Frame) (h : store s k v = some out) :
    s.frozen = false ∧ out.arg = s.arg ∧ out.parent = s.parent ∧
    out.fields k = .string v ∧ ∀ i, i ≠ k → out.fields i = s.fields i := by
  cases hf : s.frozen <;> simp [store, hf] at h
  subst out
  simp
  intro i hi
  simp [hi]

-- Compare two literal edits, including all completions of the same
-- partially observed parent. The store itself is intentionally visible.
theorem replayExact (body : Nat → Body) (s a b : Frame) (k x y : Nat) (t : Trace)
    (old : store s k x = some a) (fresh : store s k y = some b)
    (done : run body (env a) (pessimistic a.parent) = some t) :
    compatible (env a) (env b) t.2 = true ↔
      ∀ slots, Fits b.parent slots → run body (env b) slots = some t := by
  have same := (entered s k x a old).2.2.1.trans (entered s k y b fresh).2.2.1.symm
  rw [same] at done
  rw [compatibleExact _ _ _ _ _ done]
  exact ⟨fun h _ fit => GuardedSuper.completed _ _ _ _ _ fit h,
    fun h => h _ (fits _)⟩

#print axioms entered
#print axioms replayExact
end Sigfactory.SuperPrefixFrame

namespace Sigfactory.SuperPrefixFrame
open ControllerRenders SuperResult ExecutedSuper PartialLookup PartialSuper LookupPair

theorem untouched (s a b : Frame) (k x y i : Nat)
    (old : store s k x = some a) (fresh : store s k y = some b)
    (away : i ≠ k + 1) : env a i = env b i := by
  obtain ⟨_, ha, _, _, fa⟩ := entered s k x a old
  obtain ⟨_, hb, _, _, fb⟩ := entered s k y b fresh
  cases i with
  | zero => exact ha.trans hb.symm
  | succ j =>
    have h : j ≠ k := fun e => away (congrArg Nat.succ e)
    exact (fa j h).trans (fb j h).symm

theorem depends (s a b : Frame) (k x y : Nat)
    (old : store s k x = some a) (fresh : store s k y = some b)
    (change : x ≠ y) (reads : List Nat) (ne : reads ≠ []) :
    compatible (env a) (env b) reads = true ↔
      k + 1 ∉ reads ∧ compatible (env a) (env a) reads = true := by
  have ha : env a (k+1) = .string x := (entered s k x a old).2.2.2.1
  have hb : env b (k+1) = .string y := (entered s k y b fresh).2.2.2.1
  induction reads with
  | nil => contradiction
  | cons i rest ih =>
    by_cases e : i = k + 1
    · subst i
      cases rest <;> simp [compatible, ha, hb, change, truthy]
    · have eq := untouched s a b k x y i old fresh e
      cases rest with
      | nil => simp [compatible, eq, Ne.symm e]
      | cons j js =>
        simp only [compatible, Bool.and_eq_true, ih (by simp), List.mem_cons,
          Ne.symm e, false_or, eq]
        simp [and_assoc, and_comm]

#print axioms depends
end Sigfactory.SuperPrefixFrame

namespace Sigfactory.SuperPrefixFrame
open SuperResult ExecutedSuper PartialLookup PartialSuper

theorem exactReads (body : Nat → Body) (s a b : Frame) (k x y : Nat) (t : Trace)
    (old : store s k x = some a) (fresh : store s k y = some b) (change : x ≠ y)
    (done : run body (env a) (pessimistic a.parent) = some t) :
    (∀ slots, Fits b.parent slots → run body (env b) slots = some t) ↔
      k + 1 ∉ t.2 := by
  rw [← replayExact body s a b k x y t old fresh done,
      depends s a b k x y old fresh change t.2 (nonempty _ _ _ _ done)]
  exact and_iff_left ((compatibleExact _ _ _ _ _ done).mpr done)

#print axioms exactReads
end Sigfactory.SuperPrefixFrame
