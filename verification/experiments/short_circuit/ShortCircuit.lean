namespace ShortCircuit

-- Pure local reads. A missing Boolean represents Ruby nil.
abbrev Env := Nat → Option Bool

inductive Atom where
  | localVar (index : Nat)
  | literal (value : Option Bool)

def read (env : Env) : Atom → Option Bool
  | .localVar i => env i
  | .literal v => v

inductive Expr where
  | leaf (a : Atom)
  | andThen (a : Atom) (rest : Expr)
  | orElse_ (a : Atom) (rest : Expr)

def eval (env : Env) : Expr → Option Bool
  | .leaf a => read env a
  | .andThen a rest =>
    if read env a == some true then eval env rest else read env a
  | .orElse_ a rest =>
    if read env a == some true then read env a else eval env rest

-- At a terminal position only the presence of a Boolean matters.
inductive Test where
  | present (index : Nat)
  | constant (isPresent : Bool)
  | andThen (a : Atom) (rest : Test)
  | orElse_ (a : Atom) (rest : Test)

def compile : Expr → Test
  | .leaf (.localVar i) => .present i
  | .leaf (.literal v) => .constant v.isSome
  | .andThen a rest => .andThen a (compile rest)
  | .orElse_ a rest => .orElse_ a (compile rest)

def check (env : Env) : Test → Bool
  | .present i => (env i).isSome
  | .constant b => b
  | .andThen a rest =>
    match read env a with
    | none => false
    | some false => true
    | some true => check env rest
  | .orElse_ a rest => read env a == some true || check env rest

theorem exactResult (env : Env) (e : Expr) :
    check env (compile e) = (eval env e).isSome := by
  induction e with
  | leaf a => cases a <;> rfl
  | andThen a rest ih | orElse_ a rest ih =>
    cases h : read env a with
    | none => simp [compile, check, eval, h, ih]
    | some b => cases b <;> simp [compile, check, eval, h, ih]

theorem covers (envs : List Env) (e : Expr) :
    envs.all (fun env => check env (compile e)) = true ↔
      ∀ env ∈ envs, eval env e ≠ none := by
  simp [exactResult, Option.isSome_iff_ne_none]

-- Erasing a Boolean used as a condition instead would lose information.
example (env : Env) :
    eval env (.andThen (.literal (some true)) (.leaf (.literal none))) = none ∧
    eval env (.andThen (.literal (some false)) (.leaf (.literal none))) = some false :=
  ⟨rfl, rfl⟩

end ShortCircuit
