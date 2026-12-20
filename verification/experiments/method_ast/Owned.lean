import Substitution

namespace Owned
open Substitution

-- Contracts for normal results of the stated core implementations.
-- The argument to produce is arbitrary output text (the interior for
-- regexpText). Reusing an object is a separate possible behavior.
inductive Producer where
  | strip | regexpText | join | slice | deleteSuffix | gsub | reuse
  deriving DecidableEq

structure World where
  next : Nat
  live : List Nat
  bounded : ∀ k ∈ live, k < next
  heap : Nat → Text
  frozen : Nat → Bool

structure Result where
  ref : Nat
  text : Text
  frozen : Bool
  aliases : List Nat

def allocate (w : World) (s : Text) : Result :=
  ⟨w.next, s, false, w.live⟩

def produce (w : World) (s : Text) (old : Nat) : Producer → Result
  | .reuse => ⟨old, w.heap old, w.frozen old, old :: w.live⟩
  | .regexpText => allocate w ('(' :: s ++ [')'])
  | _ => allocate w s

def Exclusive (w : World) (r : Result) : Prop :=
  r.ref ≥ w.next ∧ r.frozen = false ∧ r.ref ∉ r.aliases ∧ r.aliases = w.live

theorem allocated (w : World) (s : Text) : Exclusive w (allocate w s) := by
  refine ⟨Nat.le_refl _, rfl, ?_, rfl⟩
  intro h
  exact (Nat.lt_irrefl w.next) (w.bounded w.next h)

theorem ownership (p : Producer) (known : p ≠ .reuse) (w : World) (s : Text) (old : Nat) :
    Exclusive w (produce w s old p) := by
  cases p <;> first | exact allocated w _ | contradiction

theorem reuse_blocked (w : World) (s : Text) (old : Nat) :
    ¬ Exclusive w (produce w s old .reuse) := by
  intro h
  exact h.2.2.1 List.mem_cons_self

inductive Pattern where
  | punctuationEnd | regexpWrapper
  deriving DecidableEq

-- Witness a match, without modeling the engine's greedy choice.
def Matches : Pattern → Text → Prop
  | .punctuationEnd, t => ∃ pre suffix : Text, t = pre ++ suffix ∧
      ∀ c ∈ suffix, c ∈ ".,;:!".toList
  | .regexpWrapper, t => ∃ pre suffix : Text, ∃ alt ∈ ["?-mix:".toList, ['('], [')']],
      t = pre ++ alt ++ suffix

def eligible (p : Producer) (pattern : Pattern) : Bool :=
  (p == .strip && pattern == .punctuationEnd) ||
  (p == .regexpText && pattern == .regexpWrapper)

theorem mandatory {p : Producer} {pat : Pattern} (ok : eligible p pat = true)
    (w : World) (s : Text) (old : Nat) : Matches pat (produce w s old p).text := by
  cases p <;> cases pat <;> try contradiction
  · exact ⟨s, [], (List.append_nil _).symm, by simp⟩
  · exact ⟨[], s ++ [')'], ['('], by simp, rfl⟩

-- Both variants share the same text transformer on a hit. A frozen
-- receiver raises and a normal miss returns nil.
open Classical in
noncomputable def destructive (pat : Pattern) (rewrite : Text → Text) (r : Result) :
    Option (Option Text) :=
  if r.frozen then none else if Matches pat r.text then some (some (rewrite r.text)) else some none

theorem change {p : Producer} {pat : Pattern} (ok : eligible p pat = true)
    (w : World) (s : Text) (old : Nat) (rewrite : Text → Text) :
    let r := produce w s old p
    let updated := write w.heap r.ref (rewrite r.text)
    Exclusive w r ∧ destructive pat rewrite r = some (some (rewrite r.text)) ∧
    updated r.ref = rewrite r.text ∧ ∀ k ∈ w.live, updated k = w.heap k := by
  have own := ownership p (by intro h; subst p; contradiction) w s old
  dsimp only
  refine ⟨own, ?_, by simp [write], ?_⟩
  · simp [destructive, own.2.1, mandatory ok w s old]
  · intro k hk
    have ne := Nat.ne_of_lt (Nat.lt_of_lt_of_le (w.bounded k hk) own.1)
    simp [write, ne]

#print axioms ownership
#print axioms change
end Owned
