import RegistryResults
namespace Withdrawal.EmissionScope

-- The output checker must account for every undeclared survivor.
def complete (out declared direct registry : Keys) : Bool :=
  out.all fun k => decide (k ∈ declared ∨ k ∈ direct ∨ k ∈ registry)

def completeIn (out declared direct registry : Keys) : Bool :=
  let a := within declared
  let b := within direct
  let c := within registry
  out.all fun k => a.contains k || b.contains k || c.contains k

@[csimp] theorem complete_in : @complete = @completeIn := by
  funext out declared direct registry
  simp [complete, completeIn, Bool.or_assoc]

theorem exact (out declared direct registry : Keys) :
    complete out declared direct registry = true ↔
      ∀ k ∈ out, k ∉ declared → k ∈ direct ∨ k ∈ registry := by
  simp only [complete, List.all_eq_true, decide_eq_true_eq]
  constructor
  · intro h k hk hd
    exact (h k hk).resolve_left hd
  · intro h k hk
    by_cases hd : k ∈ declared
    · exact .inl hd
    · exact .inr (h k hk hd)

theorem unique (g : Graph) (e : Emission.Evidence) (result : RegistryResults.ResultOf)
    (initial out direct registry : Keys)
    (scope : complete out e.declared direct registry = true)
    (em : Emission.checkOn g e initial out direct = true)
    (reg : RegistryResults.checkOn g e result registry = true) :
    ∀ k ∈ out, k ∉ e.declared → (e.written k).length = 1 := by
  intro k hk hd
  rcases (exact _ _ _ _).mp scope k hk hd with d | r
  · simp only [Emission.checkOn, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at em
    simp [em.2 k d, Emission.expected, hk, hd]
  · simp only [RegistryResults.checkOn, List.all_eq_true] at reg
    obtain ⟨_, _, _, _, _, written, _⟩ := RegistryResults.preserves_sound _ _ _ (reg k r)
    simp [written]

#guard !complete ["missing"] [] [] []
#guard !complete ["a", "b"] [] ["a", "a"] []
#guard complete ["a", "b", "c"] ["a"] ["b"] ["c"]

-- Result-only checks do not certify overloads. Only count full shapes.
def verifiedKeys (out declared direct shapes : Keys) : Keys :=
  (out.filter fun k => decide (k ∉ declared ∧ k ∈ direct)) ++ shapes

def agrees (expected reported : Keys) : Bool :=
  decide reported.Nodup && expected.all (· ∈ reported) && reported.all (· ∈ expected)

def verifiedIn (out declared direct shapes : Keys) : Keys :=
  let a := within declared
  let b := within direct
  (out.filter fun k => !a.contains k && b.contains k) ++ shapes

@[csimp] theorem verified_in : @verifiedKeys = @verifiedIn := by
  funext out declared direct shapes
  simp [verifiedKeys, verifiedIn]

-- No text twice, with what was seen so far in a set.
def distinct : Keys → Std.HashSet String → Bool
  | [], _ => true
  | k :: rest, seen => !seen.contains k && distinct rest (seen.insert k)

theorem distinct_iff (s : Keys) (seen : Std.HashSet String) :
    distinct s seen = true ↔ s.Nodup ∧ ∀ k ∈ s, k ∉ seen := by
  induction s generalizing seen with
  | nil => simp [distinct]
  | cons k rest ih =>
    simp only [distinct, Bool.and_eq_true, ih, List.nodup_cons, List.mem_cons, Std.HashSet.mem_insert,
      Bool.not_eq_true', ← Std.HashSet.mem_iff_contains, Bool.eq_false_iff, ne_eq, beq_iff_eq]
    grind

def agreesIn (expected reported : Keys) : Bool :=
  let a := within reported
  let b := within expected
  distinct reported ∅ && (expected.all fun k => a.contains k) && reported.all fun k => b.contains k

@[csimp] theorem agrees_in : @agrees = @agreesIn := by
  funext expected reported
  have same : distinct reported ∅ = decide reported.Nodup := by
    rw [Bool.eq_iff_iff, distinct_iff]
    simp
  simp only [agrees, agreesIn, within_eq, same]

theorem agrees_exact (out declared direct shapes reported : Keys) :
    agrees (verifiedKeys out declared direct shapes) reported = true ↔
    reported.Nodup ∧ ∀ k, k ∈ reported ↔ (k ∈ out ∧ k ∉ declared ∧ k ∈ direct) ∨ k ∈ shapes := by
  simp only [agrees, Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true,
    verifiedKeys, List.mem_append, List.mem_filter]
  grind

section
private def sample := verifiedKeys ["a", "b", "c", "d"] ["c"] ["a", "c"] ["b"]
#guard agrees sample ["b", "a"]
#guard !agrees sample ["a", "d"]
#guard !agrees sample ["a", "b", "b"]
#guard !agrees sample ["a"]
#guard !agrees sample ["a", "b", "c"]
end
end Withdrawal.EmissionScope
