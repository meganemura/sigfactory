import MethodInput

namespace EarlyExit
open MethodInput

-- Prefix statements either continue or leave the current Ruby method.
-- Both alternatives are possible, independent of the predicate.
inductive Stmt where
  | next
  | exit (body : Body)
  | fork (left right : Stmt)
  | seq (first rest : Stmt)

inductive Run (v : Values) : Stmt → Option Nat → Prop where
  | next : Run v .next none
  | exit {body obj} (h : Returns v body obj) : Run v (.exit body) (some obj)
  | left {a r} (b) (h : Run v a r) : Run v (.fork a b) r
  | right {b r} (a) (h : Run v b r) : Run v (.fork a b) r
  | stop {a obj} (b) (h : Run v a (some obj)) : Run v (.seq a b) (some obj)
  | resume {a b r} (h : Run v a none) (rest : Run v b r) : Run v (.seq a b) r

def falls : Stmt → Bool
  | .next => true
  | .exit _ => false
  | .fork a b => falls a || falls b
  | .seq a b => falls a && falls b

def lower : Stmt → Body → Body
  | .next, tail => tail
  | .exit b, _ => b
  | .fork a b, tail => .choice (lower a tail) (lower b tail)
  | .seq a b, tail => lower a (lower b tail)

theorem preserves {v s r} (run : Run v s r) :
    match r with
    | none => falls s = true ∧ ∀ t obj, Returns v t obj → Returns v (lower s t) obj
    | some obj => ∀ t, Returns v (lower s t) obj := by
  induction run with
  | next => exact ⟨rfl, fun _ _ h => h⟩
  | exit h => exact fun _ => h
  | @left a r b _ ih =>
    cases r with
    | none => exact ⟨by simp [falls, ih.1], fun t _ h => .left _ (ih.2 t _ h)⟩
    | some _ => exact fun t => .left _ (ih t)
  | @right b r a _ ih =>
    cases r with
    | none => exact ⟨by simp [falls, ih.1], fun t _ h => .right _ (ih.2 t _ h)⟩
    | some _ => exact fun t => .right _ (ih t)
  | stop b _ ih => exact fun t => ih (lower b t)
  | @resume a b r _ _ first rest =>
    cases r with
    | none => exact ⟨by simp [falls, first.1, rest.1],
        fun t _ h => first.2 _ _ (rest.2 t _ h)⟩
    | some _ => exact fun t => first.2 _ _ (rest t)

structure Plan (k : Kind) where
  stmt : Stmt
  ok : ∀ t, (falls stmt = true → Safe t k) → Safe (lower stmt t) k

def pass {k} : Plan k := ⟨.next, fun _ h => h rfl⟩

def leave {k b} (p : Safe b k) : Plan k := ⟨.exit b, fun _ _ => p⟩

def fork {k} (a b : Plan k) : Plan k :=
  ⟨.fork a.stmt b.stmt, fun t h => both
    (a.ok t (fun ha => h (by simp [falls, ha])))
    (b.ok t (fun hb => h (by simp [falls, hb])))⟩

def chain {k} (a b : Plan k) : Plan k :=
  ⟨.seq a.stmt b.stmt, fun t h => a.ok _ (fun ha =>
    b.ok t (fun hb => h (by simp [falls, ha, hb])))⟩

-- The dummy tail cannot be reached. It carries no type guarantee.
theorem close {k} (p : Plan k) (done : falls p.stmt = false) :
    Safe (lower p.stmt (.localFlow .entry)) k :=
  p.ok _ (fun h => by simp [done] at h)

theorem sound {k} (p : Plan k) (done : falls p.stmt = false)
    {v r} (run : Run v p.stmt r) : ∃ obj, r = some obj ∧ v.has k obj := by
  have h := preserves run
  cases r with
  | none => simp [done] at h
  | some obj => exact ⟨obj, rfl, close p done v obj (h _)⟩

example : falls (.fork (.exit (.text 1)) .next) = true := by decide
#print axioms sound
end EarlyExit
