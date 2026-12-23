-- Initial selection in Writer#contracted. Ruby supplies ordered expanded
-- rows, lookup results and the names extracted from each type.
import Emission

namespace Withdrawal.Candidates

structure Premise where
  state : Option String
  digest : Option String
  reviewed : Keys

def stands (p : Premise) : Bool :=
  p.state == some "active" && p.digest.any (fun d => decide (d ∈ p.reviewed))

theorem stands_iff (p : Premise) : stands p = true ↔
    p.state = some "active" ∧ ∃ d ∈ p.reviewed, p.digest = some d := by
  unfold stands
  cases p.digest <;> simp

structure Answer where
  state : String
  gem : Option String
  path : Option String
  reads : Option String
  kind : Option String
  origin : Option String

structure Row where
  key : String
  signature : String
  premises : List Premise
  gem : String
  path : String
  reads : Option String
  reaches : Option String
  writers : Keys
  generator : Option String
  statement : Option String
  compiled : Bool
  shape : String
  actual : Option String
  names : Keys
  answer : Option Answer
  isPartial : Bool

structure Context where
  written : Keys
  known : Keys

-- Reader identity takes precedence over location. Generated definitions
-- take precedence over statements when both markers are present. A member
-- read from its compiled code has neither marker.
def matchesDefinition (r : Row) (a : Answer) : Bool :=
  a.state == "defined" && a.reads == r.reads &&
    (r.reads.isSome ||
      (a.gem == some r.gem && a.path == some r.path &&
        match r.generator, r.statement with
        | some g, _ => a.kind == some "generated" && a.origin == some g
        | none, some s => a.kind == some "statement" && a.origin == some s
        | none, none => a.kind == some (if r.compiled then "compiled" else "def")))

def Definition (r : Row) (a : Answer) : Prop :=
  a.state = "defined" ∧ a.reads = r.reads ∧
    match r.reads with
    | some _ => True
    | none => a.gem = some r.gem ∧ a.path = some r.path ∧
        match r.generator, r.statement with
        | some g, _ => a.kind = some "generated" ∧ a.origin = some g
        | none, some s => a.kind = some "statement" ∧ a.origin = some s
        | none, none => a.kind = some (if r.compiled then "compiled" else "def")

theorem definition_iff (r : Row) (a : Answer) :
    matchesDefinition r a = true ↔ Definition r a := by
  unfold matchesDefinition Definition
  cases r.reads <;> cases r.generator <;> cases r.statement <;> simp [and_assoc]

def eligible (c : Context) (r : Row) : Bool :=
  r.premises.all stands &&
  ((r.reads.orElse fun _ => r.reaches).toList ++ r.writers).all (fun w => decide (w ∉ c.written)) &&
  r.actual == some r.shape && r.names.all (fun n => decide (n ∈ c.known)) &&
  r.answer.any (matchesDefinition r)

def Authorized (c : Context) (r : Row) : Prop :=
  ((((∀ p ∈ r.premises, p.state = some "active" ∧ ∃ d ∈ p.reviewed, p.digest = some d) ∧
    (∀ w ∈ (r.reads.orElse fun _ => r.reaches).toList ++ r.writers, w ∉ c.written)) ∧
    r.actual = some r.shape) ∧ (∀ n ∈ r.names, n ∈ c.known)) ∧
    ∃ a, r.answer = some a ∧ Definition r a

theorem eligible_iff (c : Context) (r : Row) : eligible c r = true ↔ Authorized c r := by
  unfold eligible Authorized
  cases r.answer <;> simp [stands_iff, definition_iff, or_imp, forall_and]

def applies (c : Context) (k : String) (r : Row) := r.key == k && eligible c r

-- A later refusal does not erase an earlier successful assignment.
def chosen (c : Context) (rs : List Row) (k : String) :=
  rs.reverse.find? (applies c k)

-- Writer overwrites ordinary assignments only when a held partial exists.
def held (c : Context) (rs : List Row) :=
  rs.filter fun r => r.isPartial && eligible c r

def arms (parts : List Row) :=
  (parts.map Row.signature).eraseDups.mergeSort (fun a b => decide (a ≤ b))

theorem arm_iff (c : Context) (rs : List Row) (k sig : String) :
    sig ∈ arms ((held c rs).filter fun r => r.key == k) ↔
      ∃ r ∈ rs, r.key = k ∧ r.isPartial = true ∧ Authorized c r ∧ r.signature = sig := by
  simp [arms, held, List.mem_eraseDups, eligible_iff, and_assoc]

def assembled (parts : List Row) (k ordinary : String) :=
  match parts.filter (fun r => r.key == k) with
  | [] => ordinary
  | first :: rest =>
    String.intercalate " | " (arms (first :: rest) ++
      [first.shape ++ " ?{ (untyped) -> untyped } -> untyped"])

def checks (c : Context) (rs : List Row) (g : Graph) (initial : Keys) :=
  initial.all (fun k => (chosen c rs k).any (fun r => assembled (held c rs) k r.signature == g.signature k)) &&
  rs.all (fun r => !eligible c r || decide (r.key ∈ initial))

-- The last eligible row of each key.
def latest (c : Context) (rs : List Row) : Std.HashMap String Row :=
  rs.foldl (fun m r => if eligible c r then m.insert r.key r else m) ∅

theorem latest_from (c : Context) (rs : List Row) (m : Std.HashMap String Row) (k : String) :
    (rs.foldl (fun m r => if eligible c r then m.insert r.key r else m) m)[k]? =
      (chosen c rs k).or m[k]? := by
  induction rs generalizing m with
  | nil => simp [chosen]
  | cons r rest ih =>
    have one : applies c k r = (r.key == k && eligible c r) := rfl
    simp only [List.foldl_cons, ih, chosen, List.reverse_cons, List.find?_append, List.find?_cons, List.find?_nil, one]
    cases List.find? (applies c k) rest.reverse <;>
      by_cases e : eligible c r = true <;> by_cases h : r.key = k <;>
        simp [e, h, beq_false_of_ne, Std.HashMap.getElem?_insert]

theorem latest_eq (c : Context) (rs : List Row) (k : String) : (latest c rs)[k]? = chosen c rs k := by
  simp [latest, latest_from]

theorem assembled_other (parts : List Row) (k ordinary : String) (h : k ∉ parts.map Row.key) :
    assembled parts k ordinary = ordinary := by
  have none : parts.filter (fun r => r.key == k) = [] := by
    simp only [List.filter_eq_nil_iff, beq_iff_eq]
    exact fun r hr e => h (List.mem_map.mpr ⟨r, hr, e⟩)
  simp [assembled, none]

def checksIn (c : Context) (rs : List Row) (g : Graph) (initial : Keys) : Bool :=
  let table := latest c rs
  let parts := held c rs
  let partly := within (parts.map Row.key)
  let known := within initial
  initial.all (fun k => (table[k]?).any fun r =>
    (if partly.contains k then assembled parts k r.signature else r.signature) == g.signature k) &&
  rs.all (fun r => !eligible c r || known.contains r.key)

@[csimp] theorem checks_in : @checks = @checksIn := by
  funext c rs g initial
  simp only [checks, checksIn, latest_eq, within_eq]
  congr 2
  funext k
  congr 1
  funext r
  by_cases h : k ∈ (held c rs).map Row.key
  · simp only [h, decide_true, ite_true]
  · simp only [h, decide_false, assembled_other _ _ _ h, Bool.false_eq_true, ite_false]

def Exact (c : Context) (rs : List Row) (g : Graph) (initial : Keys) : Prop :=
  (∀ k ∈ initial, ∃ r before later, rs = before ++ r :: later ∧
    r.key = k ∧ Authorized c r ∧ assembled (held c rs) k r.signature = g.signature k ∧
    ∀ x ∈ later, x.key = k → ¬Authorized c x) ∧
  (∀ r ∈ rs, Authorized c r → r.key ∈ initial)

theorem exact_table (c : Context) (rs : List Row) (g : Graph) (initial : Keys)
    (h : checks c rs g initial = true) : Exact c rs g initial := by
  simp only [checks, Bool.and_eq_true, List.all_eq_true] at h
  constructor
  · intro k hk
    have hit := h.1 k hk
    unfold chosen at hit
    cases e : rs.reverse.find? (applies c k) with
    | none => simp [e] at hit
    | some r =>
      simp [e] at hit
      obtain ⟨ok, after, prior, split, no⟩ := List.find?_eq_some_iff_append.mp e
      simp [applies, eligible_iff] at ok no
      refine ⟨r, prior.reverse, after.reverse, ?_, ok.1, ok.2, hit, ?_⟩
      · simpa [List.append_assoc] using congrArg List.reverse split
      · intro x hx key auth
        have bad := no x (List.mem_reverse.mp hx)
        simp [key, (eligible_iff c x).mpr auth] at bad
  · intro r hr ok
    simpa [(eligible_iff c r).mpr ok] using h.2 r hr

theorem verified (c : Context) (rs : List Row) (g : Graph) (e : Emission.Evidence)
    (initial out : Keys) (h : checks c rs g initial = true)
    (em : Emission.checks g e initial out = true) :
    Exact c rs g initial ∧ Greatest g initial out ∧
    ∀ k ∈ out, k ∉ e.declared → ∃ r ∈ rs, Authorized c r ∧ r.key = k ∧
      e.written k = [e.parse (assembled (held c rs) k r.signature)] := by
  have table := exact_table c rs g initial h
  obtain ⟨best, written, _⟩ := Emission.verified g e initial out em
  refine ⟨table, best, ?_⟩
  intro k hk own
  obtain ⟨r, b, l, eq, key, ok, sig, _⟩ := table.1 k (best.1 hk)
  exact ⟨r, by rw [eq]; simp, ok, key, by rw [sig]; exact written k hk own⟩

-- Keep the complete dependency graph even when only some rendering
-- paths have a direct correspondence between selected and emitted types.
theorem verified_on (c : Context) (rs : List Row) (g : Graph) (e : Emission.Evidence)
    (initial out scope : Keys) (h : checks c rs g initial = true)
    (em : Emission.checkOn g e initial out scope = true) :
    Exact c rs g initial ∧ Greatest g initial out ∧
    ∀ k ∈ scope, k ∈ out → k ∉ e.declared → ∃ r ∈ rs, Authorized c r ∧ r.key = k ∧
      e.written k = [e.parse (assembled (held c rs) k r.signature)] := by
  simp only [Emission.checkOn, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at em
  have table := exact_table c rs g initial h
  have best := accepted g initial out em.1
  refine ⟨table, best, ?_⟩
  intro k withinScope hk own
  obtain ⟨r, b, l, eq, key, ok, sig, _⟩ := table.1 k (best.1 hk)
  refine ⟨r, by rw [eq]; simp, ok, key, ?_⟩
  simpa [Emission.expected, own, hk, sig] using em.2 k withinScope

end Withdrawal.Candidates
