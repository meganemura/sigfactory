import Forward

namespace Defaults

-- 0 represents explicit nil. An absent keyword has no entry.
abbrev Named := List (Nat × Nat)

structure Args where
  pos : List Nat
  kw : Named
  deriving DecidableEq

structure Params where
  required : Nat
  defaults : List Nat
  keywords : List (Nat × Option Nat)

inductive Error where
  | arity | missing | unknown | invalid
  deriving DecidableEq

inductive Action where
  | finish | bare
  | send (positions : List Nat) (named : Named)

structure Frame where
  params : Params
  action : Action

inductive Outcome where
  | returned (values : List Nat)
  | failed (reason : Error)
  deriving DecidableEq

def value (actual : Named) (key : Nat) (fallback : Option Nat) :=
  (actual.lookup key).orElse fun _ => fallback

def fill (p : Params) (args : Args) : Args :=
  ⟨args.pos ++ p.defaults.drop (args.pos.length - p.required),
   p.keywords.map fun (k, d) => (k, (value args.kw k d).getD 0)⟩

def bindArgs (p : Params) (a : Args) : Except Error Args :=
  if a.pos.length < p.required || p.required + p.defaults.length < a.pos.length then .error .arity
  else if p.keywords.any (fun (k,d) => (value a.kw k d).isNone) then .error .missing
  else if a.kw.any (fun (k,_) => (p.keywords.lookup k).isNone) then .error .unknown
  else .ok (fill p a)

def locals (a : Args) := a.pos ++ a.kw.map Prod.snd

def project (a : Args) (pos : List Nat) (named : Named) : Option Args := do
  let vs ← Forward.selectArgs (locals a) pos
  let ks ← named.mapM fun (k,i) => (locals a)[i]?.map (k, ·)
  return ⟨vs, ks⟩

def step (f : Frame) (a : Args) (next : Args → Outcome) : Outcome :=
  match bindArgs f.params a with
  | .error e => .failed e
  | .ok b => match f.action with
    | .finish => .returned (locals b)
    | .bare => next b
    | .send pos named =>
      match project b pos named with
      | none => .failed .invalid
      | some supplied => next supplied

def run : List Frame → Args → Outcome
  | [], _ => .failed .invalid
  | f :: rest, a => step f a (run rest)

theorem supplied (args : Named) (k v : Nat) (d : Option Nat)
    (h : args.lookup k = some v) : value args k d = some v := by
  simp [value, h]

theorem omitted (args : Named) (k : Nat) (d : Option Nat)
    (h : args.lookup k = none) : value args k d = d := by
  simp [value, h]

theorem bound (p : Params) (a b : Args) (h : bindArgs p a = .ok b) :
    b = fill p a ∧ b.pos.length = p.required + p.defaults.length := by
  unfold bindArgs at h
  split at h
  · contradiction
  · next range =>
    simp at range
    split at h
    · contradiction
    split at h
    · contradiction
    cases h
    simp [fill]
    omega

theorem bare (p : Params) (a b : Args) (rest : List Frame)
    (h : bindArgs p a = .ok b) :
    run (⟨p, .bare⟩ :: rest) a = run rest (fill p a) := by
  simp [run, step, h, (bound p a b h).1]

theorem empty (p : Params) (a b : Args) (rest : List Frame)
    (h : bindArgs p a = .ok b) :
    run (⟨p, .send [] []⟩ :: rest) a = run rest ⟨[], []⟩ := by
  simp [run, step, h, project, Forward.selectArgs]

theorem rejected (f : Frame) (a : Args) (e : Error) (rest : List Frame)
    (h : bindArgs f.params a = .error e) :
    run (f :: rest) a = .failed e := by simp [run, step, h]

#print axioms bound
#print axioms bare
#print axioms empty
#print axioms rejected
-- Each declared keyword in a successful binding has a real source.
-- In particular the placeholder in fill is never used for a missing key.
theorem keyword_bound (p : Params) (a b : Args) (k : Nat) (d : Option Nat)
    (h : bindArgs p a = .ok b) (decl : (k,d) ∈ p.keywords) :
    ∃ v, value a.kw k d = some v ∧ (k,v) ∈ b.kw := by
  have hb := (bound p a b h).1
  unfold bindArgs at h
  split at h
  · contradiction
  split at h
  · contradiction
  next good =>
    cases hv : value a.kw k d with
    | none =>
      apply False.elim
      apply good
      exact List.any_eq_true.mpr ⟨(k,d), decl, by simp [hv]⟩
    | some n =>
      refine ⟨n, rfl, ?_⟩
      rw [hb]
      exact List.mem_map.mpr ⟨(k,d), decl, by simp [hv]⟩

#print axioms keyword_bound
theorem explicit_send (p : Params) (a b sent : Args) (pos : List Nat) (kw : Named)
    (rest : List Frame) (ok : bindArgs p a = .ok b) (pick : project b pos kw = some sent) :
    run (⟨p, .send pos kw⟩ :: rest) a = run rest sent := by
  simp [run, step, ok, pick]

theorem required_missing (p : Params) (a : Args) (k : Nat)
    (count : p.required ≤ a.pos.length ∧ a.pos.length ≤ p.required + p.defaults.length)
    (required : (k, none) ∈ p.keywords) (absent : a.kw.lookup k = none) :
    bindArgs p a = .error .missing := by
  unfold bindArgs
  split
  · next h => simp at h; omega
  · apply ite_eq_left
    exact List.any_eq_true.mpr ⟨(k, none), required, by simp [value, absent]⟩

#print axioms explicit_send
#print axioms required_missing
end Defaults
