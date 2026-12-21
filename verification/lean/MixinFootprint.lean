import DispatchEffects

namespace Sigfactory.MixinFootprint
open DispatchEffects

-- Interpret a row as an owner, local hazard for the queried method
-- (including undef) and every module that can contribute before lookup.
-- Unknown additions have arbitrary outgoing edges and hazards.
def separate (region : List String) (extra : List Row) :=
  extra.all fun r => !region.contains r.name

theorem stable (rows region extra) (ok : closed rows region = true)
    (away : separate region extra = true) :
    closed (rows ++ extra) region = true := by
  simp [closed] at ok ⊢
  simp [separate] at away
  intro n mem
  obtain ⟨⟨r,seen,name⟩, all⟩ := ok n mem
  constructor
  · exact .inl ⟨r, seen, name⟩
  · refine ⟨all, ?_⟩
    intro s fresh
    left
    intro eq
    exact away s fresh (eq.symm ▸ mem)

-- No assumption about effects outside the closed region. This also
-- covers a new outside owner including one of the protected modules.
theorem safe (rows region extra root) (ok : closed rows region = true)
    (away : separate region extra = true) (inside : root ∈ region) :
    ¬ Reaches (rows ++ extra) root :=
  fun hazard => excludes _ _ (stable _ _ _ ok away) _ hazard inside

-- Necessity for arbitrary writes at any reachable owner.
inductive Uses (rows : List Row) (root : String) : String → Prop where
  | here : Uses rows root root
  | step (r : Row) (known : r ∈ rows) (seen : Uses rows root r.name)
      (n : String) (edge : n ∈ r.calls) : Uses rows root n

theorem exposed (rows root target) (path : Uses rows root target) :
    Reaches (rows ++ [⟨target,true,[]⟩]) root := by
  suffices ∀ extra, Reaches (rows ++ extra) target → Reaches (rows ++ extra) root by
    exact this _ (.direct ⟨target,true,[]⟩ (by simp) rfl)
  induction path with
  | here => exact fun _ h => h
  | step r known _ n edge ih =>
    exact fun extra h => ih extra (.via r (List.mem_append_left _ known) n edge h)

#print axioms safe
#print axioms exposed
end Sigfactory.MixinFootprint

namespace Sigfactory.MixinFootprint
open DispatchEffects SelectorBound

-- A closed selector effect table may be extended outside the region.
-- The path inventory and primitive snapshots must remain valid.
theorem clearOutside (pin paths rows region extra)
    (ok : clear pin paths rows region = true) (away : separate region extra = true) :
    clear pin paths (rows ++ extra) region = true := by
  simp only [clear, Bool.and_eq_true_iff] at ok ⊢
  exact ⟨⟨ok.1.1, stable _ _ _ ok.1.2 away⟩, ok.2⟩

-- Quantify over actual invocations rather than assuming enumeration by name.
theorem boundedCalls {α : Type} (pin paths rows region extra)
    (ok : clear pin paths rows region = true) (away : separate region extra = true)
    (actual : α → String)
    (cover : ∀ a, ∃ p ∈ paths, possible pin p (actual a)) :
    ∀ a, ¬ Reaches (rows ++ extra) (actual a) := by
  intro a
  obtain ⟨p, seen, hit⟩ := cover a
  exact sound _ _ _ _ (clearOutside _ _ _ _ _ ok away) p seen _ hit

#guard !closed [⟨"first", false, ["hook"]⟩] ["first"]
#guard !closed [⟨"first", false, []⟩, ⟨"first", true, []⟩] ["first"]
#guard !separate ["first", "last"] [⟨"last", false, []⟩]
#print axioms boundedCalls
end Sigfactory.MixinFootprint

namespace Sigfactory.MixinFootprint
open DispatchEffects SelectorBound SendLookup Lookup PartialLookup

-- Each surviving selector must have independent target evidence.
-- A pin identifies a definition, not just an owner name.
structure Target where
  selector : String
  chain : Snapshot
  expected : Nat

def checked (pin : Nat) (paths : List Path) (rows : List Row)
    (targets : List Target) :=
  let names := targets.map Target.selector
  names.Nodup && clear pin paths rows names &&
    targets.all fun t => winner t.chain == some t.expected

theorem selected (pin paths rows targets extra)
    (ok : checked pin paths rows targets = true)
    (away : separate (targets.map Target.selector) extra = true)
    (p : Path) (seen : p ∈ paths) (name : String) (hit : possible pin p name) :
    (¬ Reaches (rows ++ extra) name) ∧
    ∃ t ∈ targets, t.selector = name ∧
      ∀ ys, Fits t.chain ys → resolve ys = some t.expected := by
  simp only [checked, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at ok
  have safe := DispatchEffects.sound _ _ _ _
    (clearOutside _ _ _ _ _ ok.1.2 away) p seen name hit
  refine ⟨safe, ?_⟩
  have mem := inRegion _ _ _ _ ok.1.2 p seen name hit
  obtain ⟨t, ht, eq⟩ := List.mem_map.mp mem
  exact ⟨t, ht, eq, fun _ h => PartialLookup.sound h (ok.2 t ht)⟩

#print axioms selected

-- Missing refresh evidence is an empty chain, never the cached chain.
def refresh (now : String → Snapshot) (t : Target) :=
  { t with chain := now t.selector }

def invalidated (now : String → Snapshot) (ts : List Target) :=
  (ts.filter fun t => winner (now t.selector) != some t.expected).map Target.selector

theorem staleExact (now ts name) :
    name ∈ invalidated now ts ↔
    ∃ t ∈ ts, t.selector = name ∧
      ∃ ys, Fits (now t.selector) ys ∧ resolve ys ≠ some t.expected := by
  simp only [invalidated, List.mem_map, List.mem_filter, bne_iff_ne, ne_eq, exactWinner]
  constructor
  · rintro ⟨t, ⟨mem, diff⟩, eq⟩
    refine ⟨t, mem, eq, ?_⟩
    apply Classical.byContradiction
    intro no
    exact diff (fun ys fit => Classical.byContradiction fun ne => no ⟨ys, fit, ne⟩)
  · rintro ⟨t, mem, eq, ys, fit, ne⟩
    exact ⟨t, ⟨mem, fun h => ne (h ys fit)⟩, eq⟩

theorem reuseExact (pin paths rows ts now)
    (ok : checked pin paths rows ts = true) :
    checked pin paths rows (ts.map (refresh now)) = true ↔ invalidated now ts = [] := by
  simp only [checked, Bool.and_eq_true, decide_eq_true_eq] at ok ⊢
  have names : (ts.map (refresh now)).map Target.selector = ts.map Target.selector := by
    simp [refresh, Function.comp_def]
  rw [names]
  simp [ok.1.1, ok.1.2, invalidated, List.filter_eq_nil_iff, refresh]

#guard invalidated (fun _ => []) [⟨"a", [], 2⟩] == ["a"]
#guard invalidated (fun _ => [none, some (.body 2)]) [⟨"a", [], 2⟩] == ["a"]
#guard invalidated (fun _ => [some (.body 2), none]) [⟨"a", [], 2⟩] == []

private def pairPins : List Target :=
  [⟨"first", [some (.body 2)], 2⟩, ⟨"last", [some (.body 3)], 3⟩]

#guard invalidated (fun n => if n == "first" then [some (.body 4)] else [some (.body 3)]) pairPins == ["first"]
#guard invalidated (fun n => if n == "first" then [some (.body 2)] else [some .blocked]) pairPins == ["last"]
#guard invalidated (fun _ => []) pairPins == ["first", "last"]
#guard invalidated (fun n => [some .miss, some (.body (if n == "first" then 2 else 3)), none]) pairPins == []

#print axioms staleExact
#print axioms reuseExact
end Sigfactory.MixinFootprint
