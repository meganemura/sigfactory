import Constructor

namespace Rebind
open Constructor Defaults

-- A single bound formal, with other slots checked separately.
-- None preserves the binding. Some 0 explicitly replaces it by nil.
def edit (bound : Nat) (write : Option Nat) := write.getD bound

def packet (key : Option Nat) (v : Nat) : Args :=
  match key with
  | none => ⟨[v], []⟩
  | some k => ⟨[], [(k,v)]⟩

def required : Option Nat → Params
  | none => ⟨1, [], []⟩
  | some k => ⟨0, [], [(k, none)]⟩

theorem received (key bound write) :
    bindArgs (required key) (packet key (edit bound write)) =
      .ok (packet key (edit bound write)) := by
  cases key <;> simp [bindArgs, required, packet, fill, value, List.lookup]

-- Possible supplied values have type input. An omission selects fallback.
-- A guarded assignment may independently fire or be skipped.
def check (input rhs parent : Ty) (fallback : Tag) :=
  subset input parent && parent.tags.contains fallback && subset rhs parent

def admissible (input rhs : Ty) (initial change : Option Tag) :=
  (∀ t, initial = some t → t ∈ input.tags) ∧
  (∀ t, change = some t → t ∈ rhs.tags)

theorem exactCheck (input rhs parent : Ty) (fallback : Tag) :
    check input rhs parent fallback = true ↔
      ∀ initial change, admissible input rhs initial change →
        change.getD (initial.getD fallback) ∈ parent.tags := by
  simp only [check, Bool.and_eq_true, subset_iff, List.contains_iff_mem]
  constructor
  · rintro ⟨⟨hi, hf⟩, hr⟩ i w ⟨a,b⟩
    cases w with
    | some t => exact hr t (b t rfl)
    | none =>
      cases i with
      | none => exact hf
      | some t => exact hi t (a t rfl)
  · intro h
    exact ⟨⟨fun t ht => h (some t) none (by simp [admissible, ht]),
      h none none (by simp [admissible])⟩,
      fun t ht => h none (some t) (by simp [admissible, ht])⟩

#print axioms received
#print axioms exactCheck
end Rebind

namespace Rebind
open Constructor Defaults

theorem parentSafe (input rhs parent : Ty) (kind : Nat → Tag)
    (key : Option Nat) (d : Nat) (i w : Option Nat)
    (ok : check input rhs parent (kind d) = true)
    (facts : admissible input rhs (i.map kind) (w.map kind)) :
    ∃ v, bindArgs (required key) (packet key (edit (i.getD d) w)) =
      .ok (packet key v) ∧ kind v ∈ parent.tags := by
  refine ⟨_, received key (i.getD d) w, ?_⟩
  have h := (exactCheck input rhs parent (kind d)).mp ok _ _ facts
  cases i <;> cases w <;> exact h

#print axioms parentSafe
end Rebind

namespace Rebind
open Constructor

-- Writes are supplied in execution order. A skipped branch has no entry.
def finalValue (bound : Nat) (writes : List Nat) :=
  writes.foldl (fun _ v => v) bound

theorem lastWrite (bound : Nat) (writes : List Nat) (v : Nat) :
    finalValue bound (writes ++ [v]) = v := by
  simp [finalValue, List.foldl_append]

theorem requiredSafe (parent : Ty) (kind : Nat → Tag) (key : Option Nat)
    (bound : Nat) (writes : List Nat) :
    (∃ v, Defaults.bindArgs (required key) (packet key (finalValue bound writes)) =
      .ok (packet key v) ∧ kind v ∈ parent.tags) ↔
    kind ((writes.getLast?).getD bound) ∈ parent.tags := by
  have h : finalValue bound writes = (writes.getLast?).getD bound := by
    induction writes generalizing bound with
    | nil => rfl
    | cons x xs ih =>
      change finalValue x xs = _
      rw [ih]
      cases xs with
      | nil => rfl
      | cons y ys => simp [List.getLast?_eq_some_getLast]
  have hit := received key (finalValue bound writes) none
  simp only [edit, Option.getD_none] at hit
  rw [hit, h]
  cases key <;> simp [packet]

#print axioms requiredSafe
end Rebind
