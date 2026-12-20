import Defaults

namespace Dependent

-- Keys stand for distinct Ruby parameter names. Tokens stand for values,
-- including nil. Only the outer Option distinguishes an omitted argument.
inductive Expr where
  | required
  | literal (v : Nat)
  | read (key : Nat)
  deriving DecidableEq

abbrev Params := List (Nat × Expr)
abbrev Actual := List (Option Nat)
abbrev Result := Option (List Nat × List Nat)

def locate (key : Nat) : List Nat → Option Nat
  | [] => none
  | k :: ks => if key = k then some 0 else (locate key ks).map Nat.succ

def lower (names : List Nat) : Expr → Expr
  | .read k => ((locate k names).map Expr.read).getD .required
  | e => e

def compile (names : List Nat) : Params → Params
  | [] => []
  | (k, e) :: ps => (k, lower names e) :: compile (names ++ [k]) ps

def eval (fetch : Nat → Option Nat) : Expr → Option Nat
  | .required => none
  | .literal v => some v
  | .read k => fetch k

def named (env : List (Nat × Nat)) (log : List Nat) : Params → Actual → Result
  | [], [] => some (env.map Prod.snd, log)
  | (k,e) :: ps, a :: rest => do
    let v ← a.orElse fun _ => eval (fun n => env.lookup n) e
    named (env ++ [(k,v)]) (if a.isSome then log else log ++ [k]) ps rest
  | _, _ => none

def indexed (vs log : List Nat) : Params → Actual → Result
  | [], [] => some (vs, log)
  | (k,e) :: ps, a :: rest => do
    let v ← a.orElse fun _ => eval (fun i => vs[i]?) e
    indexed (vs ++ [v]) (if a.isSome then log else log ++ [k]) ps rest
  | _, _ => none

theorem locate_eq (env : List (Nat × Nat)) (key : Nat) :
    (locate key (env.map Prod.fst)).bind (fun i => (env.map Prod.snd)[i]?) =
      env.lookup key := by
  induction env with
  | nil => rfl
  | cons pair tail ih =>
    obtain ⟨k, v⟩ := pair
    by_cases h : key = k
    · subst k
      simp [locate]
    · have neq : (key == k) = false := by simpa using h
      simp [locate, h, List.lookup, neq]
      cases c : locate key (tail.map Prod.fst) <;> simpa [c] using ih

theorem lower_eq (env : List (Nat × Nat)) (e : Expr) :
    eval (fun i => (env.map Prod.snd)[i]?) (lower (env.map Prod.fst) e) =
      eval (fun n => env.lookup n) e := by
  cases e with
  | required | literal => rfl
  | read key =>
    simp only [lower, eval, ← locate_eq env key]
    cases locate key (env.map Prod.fst) <;> rfl

-- Equality includes failure and the order of defaults actually used.
theorem preserves (env : List (Nat × Nat)) (log : List Nat) (ps : Params) (args : Actual) :
    indexed (env.map Prod.snd) log (compile (env.map Prod.fst) ps) args =
      named env log ps args := by
  induction ps generalizing env log args with
  | nil => cases args <;> rfl
  | cons pair ps ih =>
    obtain ⟨k,e⟩ := pair
    cases args with
    | nil => rfl
    | cons a rest =>
      simp only [compile, indexed, named, lower_eq]
      cases a.orElse (fun _ => eval (fun n => env.lookup n) e) with
      | none => rfl
      | some v =>
        simpa using ih (env ++ [(k,v)]) (if a.isSome then log else log ++ [k]) rest

theorem skip (vs log : List Nat) (k v : Nat) (e : Expr) (ps : Params) (args : Actual) :
    indexed vs log ((k,e) :: ps) (some v :: args) =
      indexed (vs ++ [v]) log ps args := by simp [indexed]

-- Package bound locals for the next frame. The layout is supplied by
-- the projector, with positional parameters before keyword parameters.
def sendBound (n : Nat) (keys : List Nat) (action : Defaults.Action)
    (bound : Result) : Option Defaults.Args := do
  let (vs, _) ← bound
  guard (vs.length == n + keys.length)
  let args : Defaults.Args := ⟨vs.take n, keys.zip (vs.drop n)⟩
  match action with
  | .bare => return args
  | .send pos kw => Defaults.project args pos kw
  | .finish => none

theorem forwarding_preserved (ps : Params) (args : Actual)
    (n : Nat) (keys : List Nat) (action : Defaults.Action) :
    sendBound n keys action (indexed [] [] (compile [] ps) args) =
    sendBound n keys action (named [] [] ps args) := by
  exact congrArg (sendBound n keys action) (preserves [] [] ps args)

-- def initialize(x, y = x) = super
def init : Params := [(0,.required), (1,.read 0)]

theorem omitted (x : Nat) :
    indexed [] [] (compile [] init) [some x, none] = some ([x,x], [1]) ∧
    sendBound 2 [] .bare (indexed [] [] (compile [] init) [some x, none]) =
      some ⟨[x,x], []⟩ := by exact ⟨rfl, rfl⟩

theorem supplied (x y : Nat) :
    indexed [] [] (compile [] init) [some x, some y] = some ([x,y], []) ∧
    sendBound 2 [] .bare (indexed [] [] (compile [] init) [some x, some y]) =
      some ⟨[x,y], []⟩ := by exact ⟨rfl, rfl⟩

-- Any value predicate (e.g. membership in a type) transfers by equality.
theorem parent_type (P : Nat → Prop) (x : Nat) (hx : P x)
    (a b : Nat) (sent : sendBound 2 [] .bare
      (indexed [] [] (compile [] init) [some x, none]) = some ⟨[a,b], []⟩) :
    P a ∧ P b := by
  rw [(omitted x).2] at sent
  cases sent
  exact ⟨hx, hx⟩

-- Even a valid x cannot guarantee a non-nil y when supplied explicitly.
-- As in Defaults, zero is the token for nil.
theorem explicit_nil :
    sendBound 2 [] .bare (indexed [] [] (compile [] init) [some 1, some 0]) =
      some ⟨[1,0], []⟩ := by decide

#print axioms preserves
#print axioms skip
#print axioms forwarding_preserved
#print axioms parent_type
end Dependent
