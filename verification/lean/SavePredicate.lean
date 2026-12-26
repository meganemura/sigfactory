import PredicateTree
import SaveBoundary

namespace Sigfactory.SavePredicate
open PredicateTree SaveBoundary

-- The last leaf is a fresh occurrence of a dirty predicate. Even if
-- the same Ruby selector occurred earlier, its occurrence id differs.
def answer (prefixResult : Bool × List Nat) (id : Nat) (flag : Bool) :=
  if prefixResult.1 then prefixResult else (flag, prefixResult.2 ++ [id])

theorem appendTest (env : Nat → Option Bool) (prefixTree : Expr) (p : Bool × List Nat)
    (id : Nat) (flag : Bool) (prior : decideTree env prefixTree = some p)
    (known : env id = some flag) :
    decideTree env (.gate false prefixTree (.leaf id)) = some (answer p id flag) := by
  obtain ⟨v, xs⟩ := p
  cases v <;> simp [decideTree, prior, known, answer]

theorem reached (p : Bool × List Nat) (id : Nat) (flag : Bool) (fresh : id ∉ p.2) :
    id ∈ (answer p id flag).2 ↔ p.1 = false := by
  cases p with
  | mk v xs => cases v <;> simp_all [answer]

theorem savedDiff {α : Type} [DecidableEq α] (p : Bool × List Nat) (id : Nat)
    (src dst : Option α) (s : State α) :
    answer p id (observe src dst (save s)).1 ≠
      answer p id (observe src dst (save (save s))).1 ↔
      p.1 = false ∧ (observe src dst s).2 = true := by
  simp only [transfer]
  obtain ⟨v, xs⟩ := p
  cases v <;> cases (observe src dst s).2 <;> simp [answer]

#print axioms appendTest
#print axioms reached
#print axioms savedDiff

-- false triggers an OR suffix, true triggers an AND suffix.
def extend (trigger : Bool) (lhs rhs : Bool × List Nat) :=
  if lhs.1 == trigger then (rhs.1, lhs.2 ++ rhs.2) else lhs

theorem extendTree (env : Nat → Option Bool) (trigger : Bool) (x y : Expr)
    (p q : Bool × List Nat) (left : decideTree env x = some p)
    (right : decideTree env y = some q) :
    decideTree env (.gate trigger x y) = some (extend trigger p q) := by
  obtain ⟨l, xs⟩ := p
  obtain ⟨r, ys⟩ := q
  cases trigger <;> cases l <;> simp [decideTree, left, right, extend]

def hidden (a b : Bool × List Nat) := a.1 = b.1 ∧ a.2 ≠ b.2

theorem hiddenExact {α : Type} [DecidableEq α] (p q : Bool × List Nat) (id : Nat)
    (src dst : Option α) (s : State α) (trigger : Bool) :
    hidden (extend trigger (answer p id (observe src dst (save s)).1) q)
      (extend trigger (answer p id (observe src dst (save (save s))).1) q) ↔
      p.1 = false ∧ (observe src dst s).2 = true ∧ q.1 ≠ trigger ∧ q.2 ≠ [] := by
  simp only [transfer]
  obtain ⟨l, xs⟩ := p
  obtain ⟨r, ys⟩ := q
  cases trigger <;> cases l <;> cases r <;> cases (observe src dst s).2 <;>
    simp [hidden, extend, answer, List.append_assoc]

#print axioms extendTree
#print axioms hiddenExact

-- The second invocation inherits the first one's state. The prefix
-- and dirty predicate are pure with respect to this particular state.
def effect {σ : Type} (step : σ → σ) (trigger : Bool) (lhs : Bool × List Nat) (s : σ) :=
  if lhs.1 == trigger then step s else s

def cumulative {σ : Type} (step : σ → σ) (trigger : Bool)
    (first second : Bool × List Nat) (s : σ) :=
  let mid := effect step trigger first s
  (mid, effect step trigger second mid)

theorem callerExact {σ β : Type} (step : σ → σ) (view : σ → β)
    (trigger : Bool) (first second : Bool × List Nat) (s : σ) :
    (let pair := cumulative step trigger first second s
     view pair.1 ≠ view pair.2) ↔
      second.1 = trigger ∧
      view (effect step trigger first s) ≠ view (step (effect step trigger first s)) := by
  unfold cumulative
  by_cases h : second.1 = trigger <;> simp [effect, h]

theorem hiddenCaller {α σ β : Type} [DecidableEq α]
    (p q : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α)
    (trigger : Bool) (step : σ → σ) (view : σ → β) (initial : σ)
    (masked : hidden (extend trigger (answer p id (observe src dst (save s)).1) q)
      (extend trigger (answer p id (observe src dst (save (save s))).1) q)) :
    (let pair := cumulative step trigger (answer p id (observe src dst (save s)).1)
       (answer p id (observe src dst (save (save s))).1) initial
     view pair.1 ≠ view pair.2) ↔
      trigger = false ∧ view initial ≠ view (step initial) := by
  obtain ⟨hp, hm, _, _⟩ := (hiddenExact p q id src dst s trigger).mp masked
  cases trigger <;> simp [cumulative, effect, answer, transfer, hp, hm]

#print axioms callerExact
#print axioms hiddenCaller

-- Repeating the same path is harmless for this observation precisely
-- when the second application is invisible or the suffix never runs.
theorem repeatExact {σ β : Type} (step : σ → σ) (view : σ → β)
    (trigger : Bool) (lhs : Bool × List Nat) (s : σ) :
    (let pair := cumulative step trigger lhs lhs s
     view pair.1 ≠ view pair.2) ↔
      lhs.1 = trigger ∧ view (step s) ≠ view (step (step s)) := by
  rw [callerExact]
  by_cases h : lhs.1 = trigger <;> simp [effect, h]

theorem samePath (p q : Bool × List Nat) (id : Nat) (a b trigger : Bool)
    (nonempty : q.2 ≠ [])
    (eq : extend trigger (answer p id a) q = extend trigger (answer p id b) q) :
    answer p id a = answer p id b := by
  obtain ⟨l, xs⟩ := p
  cases l <;> cases trigger <;> cases a <;> cases b <;>
    simp_all [extend, answer, List.append_assoc]

#print axioms repeatExact
#print axioms samePath

-- The trailing expression raises whenever reached in after_save.
-- Report the failing save (0 for success) and persisted scalar.
def raising {α : Type} [DecidableEq α] (shared extra trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) : Nat × α :=
  let fails := fun snap => (answer p id (observe src dst snap).1).1 == trigger
  if fails (save s) then (1, s.stored)
  else if extra && fails (save (save s)) then (2, if shared then s.stored else s.current)
  else (0, s.current)

theorem secondFailure {α : Type} [DecidableEq α] (shared trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) :
    (raising shared true trigger p id src dst s).1 = 2 ↔
      p.1 = false ∧ (observe src dst s).2 = true ∧ trigger = false := by
  obtain ⟨v, xs⟩ := p
  cases v <;> cases trigger <;> cases h : (observe src dst s).2 <;>
    simp [raising, transfer, answer, h]

theorem rollbackDiff {α : Type} [DecidableEq α] (trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) :
    (raising true true trigger p id src dst s).2 ≠
      (raising false true trigger p id src dst s).2 ↔
      (raising true true trigger p id src dst s).1 = 2 := by
  have diff : (observe src dst s).2 = true → s.stored ≠ s.current := by
    simp [observe, matchesPair]
    grind
  obtain ⟨v, xs⟩ := p
  cases v <;> cases trigger <;> cases h : (observe src dst s).2 <;>
    simp [raising, transfer, answer, h] <;> exact diff h

#print axioms secondFailure
#print axioms rollbackDiff

-- A commit callback can escape after persistence. A shared transaction
-- runs it once, observing the last save on the same instance.
def committed {α : Type} [DecidableEq α] (shared extra trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) : Nat × α :=
  let fails := fun snap => (answer p id (observe src dst snap).1).1 == trigger
  let first := !(shared && extra) && fails (save s)
  let second := extra && fails (save (save s))
  (if first then 1 else if second then 2 else 0, s.current)

theorem separateError {α : Type} [DecidableEq α] (extra trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) :
    (committed false extra trigger p id src dst s).1 =
      (raising false extra trigger p id src dst s).1 := by
  simp [committed, raising]
  grind

theorem phaseReadback {α : Type} [DecidableEq α] (shared extra trigger : Bool)
    (p : Bool × List Nat) (id : Nat) (src dst : Option α) (s : State α) :
    (committed shared extra trigger p id src dst s).2 ≠
      (raising shared extra trigger p id src dst s).2 ↔
      s.current ≠ s.stored ∧
      ((raising shared extra trigger p id src dst s).1 = 1 ∨
        shared = true ∧ (raising shared extra trigger p id src dst s).1 = 2) := by
  cases shared <;> simp [committed, raising] <;> grind

#print axioms separateError
#print axioms phaseReadback

-- A caller reloads after a transient exception and retries exactly once.
-- The second attempt succeeds. The returned pair is (value, saved flag).
def retryOnce {α : Type} [DecidableEq α] (op : α → α) (src dst : Option α)
    (original : α) (out : Nat × α) : α × Bool :=
  if out.1 = 0 then (out.2, matchesPair src dst original out.2)
  else (op out.2, matchesPair src dst out.2 (op out.2))

theorem retryExact {α : Type} [DecidableEq α] (op : α → α) (a : α)
    (p : Bool × List Nat) (id : Nat) (trigger : Bool) :
    (let s : State α := ⟨a, a, op a⟩
     let early := raising false false trigger p id none none s
     let late := committed false false trigger p id none none s
     (retryOnce op none none a early).1 = (retryOnce op none none a late).1 ↔
       early.1 = 0 ∨ op (op a) = op a) := by
  simp [raising, committed, retryOnce]
  split <;> simp [eq_comm]

theorem retryHistory {α : Type} [DecidableEq α] (op : α → α) (a : α) :
    retryOnce op none none a (1, a) = retryOnce op none none a (1, op a) ↔
      op a = a := by
  by_cases h : op (op a) = op a
  · simp [retryOnce, matchesPair, accepts, h] <;> grind
  · have ne : op a ≠ a := fun eq => h (congrArg op eq)
    simp [retryOnce, Ne.symm h, ne]

#print axioms retryExact
#print axioms retryHistory

-- True means this failed attempt committed before raising.
def reloads {α : Type} (f : α → α) (a : α) : List Bool → α
  | [] => a
  | persisted :: rest => reloads f (if persisted then f a else a) rest

def applyN {α : Type} (f : α → α) (a : α) : Nat → α
  | 0 => a
  | n + 1 => applyN f (f a) n

theorem byCommits {α : Type} (f : α → α) (a : α) (xs : List Bool) :
    reloads f a xs = applyN f a (xs.count true) := by
  induction xs generalizing a with
  | nil => rfl
  | cons b xs ih => cases b <;> simp [reloads, applyN, ih]

theorem allRetries {α : Type} (f : α → α) (a : α) :
    (∀ xs, f (reloads f a xs) = f a) ↔ f (f a) = f a := by
  constructor
  · intro h
    exact h [true]
  · intro h
    suffices ∀ xs, reloads f a xs = a ∨ reloads f a xs = f a by
      intro xs
      rcases this xs with e | e <;> rw [e] <;> simp [h]
    intro xs
    rw [byCommits]
    have fix : ∀ n, applyN f (f a) n = f a := by
      intro n
      induction n with
      | zero => rfl
      | succ n ih => rw [applyN, h, ih]
    cases xs.count true with
    | zero => exact .inl rfl
    | succ n => exact .inr (fix n)

#print axioms byCommits
#print axioms allRetries

-- One outside operation is serialized between the failed attempt and
-- the caller's fresh read. A committed first operation must not be repeated.
def freshInput {α : Type} (f g : α → α) (a : α) (didCommit : Bool) :=
  g (reloads f a [didCommit])

def onceResult {α : Type} (f g : α → α) (a : α) (didCommit : Bool) :=
  let v := freshInput f g a didCommit
  if didCommit then v else f v

theorem recomputeExact {α : Type} (f g : α → α) (a : α) (b : Bool) :
    f (freshInput f g a b) = onceResult f g a b ↔
      b = false ∨ f (g (f a)) = g (f a) := by
  cases b <;> simp [freshInput, onceResult, reloads]

theorem frozenExact {α : Type} (f g : α → α) (a : α) (b : Bool) :
    f a = onceResult f g a b ↔
      if b then f a = g (f a) else f a = f (g a) := by
  cases b <;> rfl

-- Even knowing the initial input and operation, identical readbacks
-- need not permit a single decision correct in both histories.
theorem indistinguishable {α : Type} (f g h : α → α) (a : α)
    (same : freshInput f g a false = freshInput f h a true)
    (moves : f (g a) ≠ g a) :
    ¬ ∃ policy : α → α,
      policy (freshInput f g a false) = onceResult f g a false ∧
      policy (freshInput f h a true) = onceResult f h a true := by
  rintro ⟨policy, left, right⟩
  simp only [onceResult, Bool.false_eq_true, ↓reduceIte, ← same] at left right
  exact moves (left.symm.trans right)

#print axioms recomputeExact
#print axioms frozenExact
#print axioms indistinguishable

-- Fix the original input and even disclose the outside assignment.
-- If that assignment can replace the value arbitrarily, readback-only
-- recovery for every history exists exactly for identity operations.
theorem readbackLimit {α : Type} (f : α → α) (a : α) :
    (∀ v : α, ∃ policy : α → α, ∀ b : Bool,
      policy (freshInput f (fun _ => v) a b) = onceResult f (fun _ => v) a b) ↔
    ∀ v, f v = v := by
  constructor
  · intro h v
    obtain ⟨policy, correct⟩ := h v
    exact (correct false).symm.trans (correct true)
  · intro h v
    refine ⟨id, ?_⟩
    intro b
    cases b <;> simp [onceResult, h]

#print axioms readbackLimit

-- One fresh operation identity. Outside writes preserve its receipt.
inductive Action (α : Type) where
  | attempt (commits : Bool)
  | outside (change : α → α)

structure Ledger (α : Type) where
  value : α
  recorded : Bool
  applications : Nat

def advance {α : Type} (f : α → α) (s : Ledger α) : Action α → Ledger α
  | .outside g => { s with value := g s.value }
  | .attempt success =>
    if success && !s.recorded then ⟨f s.value, true, s.applications + 1⟩ else s

theorem bounded {α : Type} (f : α → α) (s : Ledger α) (xs : List (Action α))
    (inv : s.applications = s.recorded.toNat) :
    (xs.foldl (advance f) s).applications = (xs.foldl (advance f) s).recorded.toNat := by
  refine List.foldlRecOn (motive := fun l => l.applications = l.recorded.toNat)
    xs (advance f) (b := s) inv ?_
  intro l ih x _
  obtain ⟨a, b, n⟩ := l
  cases x with
  | outside => exact ih
  | attempt ok => cases ok <;> cases b <;> simp_all [advance]

theorem oneApplication {α : Type} (f : α → α) (a : α) (xs : List (Action α)) :
    (advance f (xs.foldl (advance f) ⟨a, false, 0⟩) (.attempt true)).applications = 1 := by
  have inv := bounded f ⟨a, false, 0⟩ xs rfl
  generalize xs.foldl (advance f) ⟨a, false, 0⟩ = s at *
  obtain ⟨v, b, n⟩ := s
  cases b <;> simp_all [advance]

def recover {α : Type} (f g : α → α) (a : α) (written recorded : Bool) :=
  advance f ⟨freshInput f g a written, recorded, written.toNat⟩ (.attempt true)

theorem receiptExact {α : Type} (f g : α → α) (a : α) (written recorded : Bool) :
    ((recover f g a written recorded).value = onceResult f g a written ∧
      (recover f g a written recorded).applications = 1) ↔ written = recorded := by
  cases written <;> cases recorded <;> simp [recover, advance, onceResult]

#print axioms oneApplication
#print axioms receiptExact

-- Independent specification: apply f at the first committed attempt,
-- replay only outside operations afterwards. Append a successful attempt
-- if no earlier one committed.
def outsideOnly {α : Type} (a : α) : List (Action α) → α
  | [] => a
  | .attempt _ :: rest => outsideOnly a rest
  | .outside g :: rest => outsideOnly (g a) rest

def orderedOnce {α : Type} (f : α → α) (a : α) : List (Action α) → α
  | [] => f a
  | .attempt true :: rest => outsideOnly (f a) rest
  | .attempt false :: rest => orderedOnce f a rest
  | .outside g :: rest => orderedOnce f (g a) rest

theorem recordedOrder {α : Type} (f : α → α) (a : α) (xs : List (Action α)) :
    xs.foldl (advance f) ⟨a, true, 1⟩ = ⟨outsideOnly a xs, true, 1⟩ := by
  induction xs generalizing a with
  | nil => rfl
  | cons x xs ih =>
    cases x <;> simp [advance, outsideOnly, ih]

theorem serialOrder {α : Type} (f : α → α) (a : α) (xs : List (Action α)) :
    advance f (xs.foldl (advance f) ⟨a, false, 0⟩) (.attempt true) =
      ⟨orderedOnce f a xs, true, 1⟩ := by
  induction xs generalizing a with
  | nil => rfl
  | cons x xs ih =>
    cases x with
    | outside g => exact ih (g a)
    | attempt ok =>
      cases ok
      · exact ih a
      · simp [advance, orderedOnce, recordedOrder]

#print axioms serialOrder
end Sigfactory.SavePredicate
