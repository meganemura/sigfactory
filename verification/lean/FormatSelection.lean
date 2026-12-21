-- Fresh Collector with direct registrations only. Key 0 is Mime::ALL.
-- Result 0 is Ruby nil (including an unmodified bare variant collector).
namespace Sigfactory.FormatSelection

abbrev Arm := Nat × Nat
abbrev Table := Nat → Option Nat

def register (m : Table) (a : Arm) : Table :=
  fun k => if k = a.1 then (m k).or (some a.2) else m k

def first (k : Nat) : List Arm → Option Nat
  | [] => none
  | a :: rest => if k = a.1 then some a.2 else first k rest

theorem priority (arms : List Arm) (m : Table) (k : Nat) :
    arms.foldl register m k = (m k).or (first k arms) := by
  induction arms generalizing m with
  | nil => simp [first]
  | cons a rest ih =>
    rw [List.foldl_cons, ih]
    simp only [register, first]
    split <;> cases m k <;> rfl

-- None means no justified selection, never an inferred nil.
def select (arms : List Arm) (key : Nat) :=
  (first key arms).or (first 0 arms)

theorem fetched (arms : List Arm) (key : Nat) :
    let m := arms.foldl register (fun _ => none)
    (m key).or (m 0) = select arms key := by
  simp [priority, select]

theorem source (arms : List Arm) (key t : Nat) (ok : first key arms = some t) :
    (key,t) ∈ arms := by
  induction arms with
  | nil => simp [first] at ok
  | cons a rest ih =>
    rw [first] at ok
    split at ok
    · rename_i h
      simp [h, ← Option.some.inj ok]
    · exact List.mem_cons_of_mem _ (ih ok)

theorem covered (arms : List Arm) (key t : Nat) (ok : select arms key = some t) :
    t ∈ arms.map Prod.snd := by
  unfold select at ok
  cases h : first key arms with
  | none =>
    simp [h] at ok
    exact List.mem_map.mpr ⟨(0,t), source _ _ _ ok, rfl⟩
  | some v =>
    simp [h] at ok
    subst v
    exact List.mem_map.mpr ⟨(key,t), source _ _ _ h, rfl⟩

#print axioms fetched
#print axioms covered
end Sigfactory.FormatSelection
