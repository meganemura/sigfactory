import MixinFootprint

namespace Sigfactory.MixinAlias
open DispatchEffects MixinFootprint

-- Names are resolved lexical slots. Object tokens stay stable for the trace.
abbrev Env := String → Option String

inductive Event where
  | bind (slot : String) (obj : Option String)
  | copy (dst src : String)
  | write (slot : String)

def set (env : Env) (dst : String) (obj : Option String) : Env :=
  fun slot => if slot = dst then obj else env slot

-- Resolve writes when they happen, never against the final environment.
def writes (env : Env) : List Event → Option (List Row)
  | [] => some []
  | .bind dst obj :: es => writes (set env dst obj) es
  | .copy dst src :: es => writes (set env dst (env src)) es
  | .write slot :: es => do
    let id ← env slot
    let rest ← writes env es
    return ⟨id,true,[]⟩ :: rest

def clear (region : List String) (env : Env) : List Event → Bool
  | [] => true
  | .bind dst obj :: es => clear region (set env dst obj) es
  | .copy dst src :: es => clear region (set env dst (env src)) es
  | .write slot :: es =>
    match env slot with
    | none => false
    | some id => !region.contains id && clear region env es

theorem exact (region env es) :
    clear region env es = true ↔
      ∃ rows, writes env es = some rows ∧ separate region rows = true := by
  induction es generalizing env with
  | nil => simp [clear, writes, separate]
  | cons e es ih =>
    cases e with
    | bind dst obj => exact ih _
    | copy dst src => exact ih _
    | write slot =>
      cases h : env slot with
      | none => simp [clear, writes, h]
      | some id =>
        cases r : writes env es <;> simp [clear, writes, h, ih, r, separate]

-- The region was fixed by the objects already installed at the join.
theorem safe (rows region env es root) (ok : closed rows region = true)
    (away : clear region env es = true) (inside : root ∈ region) :
    ∃ extra, writes env es = some extra ∧ ¬ Reaches (rows ++ extra) root := by
  obtain ⟨extra, h, disjoint⟩ := (exact _ _ _).mp away
  exact ⟨extra, h, MixinFootprint.safe _ _ _ _ ok disjoint inside⟩

-- If the region contains only reachable owners, even one overlapping
-- write introduces an abstract hazard. Unknown writes cannot certify.
theorem necessary (rows region env es root)
    (reachable : ∀ id ∈ region, Uses rows root id)
    (extra : List Row) (known : writes env es = some extra)
    (unchanged : ¬ Reaches (rows ++ extra) root) :
    clear region env es = true := by
  have hazards : ∀ r ∈ extra, r.hazard = true := by
    clear unchanged
    induction es generalizing env extra with
    | nil => simp [writes] at known; subst extra; simp
    | cons e es ih =>
      cases e with
      | bind dst obj => exact ih _ _ known
      | copy dst src => exact ih _ _ known
      | write slot =>
        cases h : env slot <;> cases w : writes env es <;> simp [writes, h, w] at known
        subst extra
        simp; exact ih env _ w
  apply (exact _ _ _).mpr
  refine ⟨extra, known, ?_⟩
  simp [separate]
  intro r hr overlap
  apply unchanged
  have path := reachable r.name overlap
  have lift : ∀ id, Uses rows root id → Reaches (rows ++ extra) id →
      Reaches (rows ++ extra) root := by
    intro id path'
    induction path' with
    | here => exact fun h => h
    | step row seen _ n edge ih =>
      exact fun h => ih (.via row (List.mem_append_left _ seen) n edge h)
  exact lift _ path (.direct r (List.mem_append_right _ hr) (hazards r hr))

#print axioms necessary
#print axioms exact
#print axioms safe
end Sigfactory.MixinAlias
