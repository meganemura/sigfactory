namespace Sigfactory.CreateCompletion

inductive Finish where
  | normal (tag : Nat)
  | rollback | abort | error

inductive Reply where
  | success | nilResult | uncaught | raised
  deriving DecidableEq

inductive Scope where
  | solo | joined | nested | guarded
  deriving DecidableEq

structure Seen where
  reply : Reply
  kept : Bool
  deriving DecidableEq

-- The insert and callback writes have run. An exception escaping an
-- owned boundary rolls both back. A joined boundary has no local undo.
def save (owns : Bool) : Finish → Seen
  | .normal _ => ⟨.success, true⟩
  | .rollback => ⟨.nilResult, !owns⟩
  | .abort => ⟨.uncaught, !owns⟩
  | .error => ⟨.raised, !owns⟩

def enclosing (guardNil : Bool) (s : Seen) : Seen :=
  match s.reply with
  | .success => s
  | .nilResult => if guardNil then ⟨.nilResult, false⟩ else s
  | .uncaught | .raised => {s with kept := false}

-- Rescue outside the optional savepoint, then commit the outer transaction.
def observe (mode : Scope) (x : Finish) : Seen :=
  match mode with
  | .solo => save true x
  | .joined => save false x
  | .nested => enclosing false (save false x)
  | .guarded => enclosing true (save false x)

theorem ignoresValue (mode : Scope) (a b : Nat) :
    observe mode (.normal a) = observe mode (.normal b) := by cases mode <;> rfl

theorem differs (mode : Scope) (x : Finish) :
    observe mode x ≠ observe .solo x ↔
      (mode = .joined ∧ (save false x).reply ≠ .success) ∨
      (mode = .nested ∧ (save false x).reply = .nilResult) := by
  cases mode <;> cases x <;> simp [observe, enclosing, save]

theorem restore (x : Finish) : observe .guarded x = observe .solo x := by
  cases x <;> rfl

#print axioms ignoresValue
#print axioms differs
#print axioms restore

inductive CatchSite where
  | inside | between | outside
  deriving DecidableEq

structure Trace where
  reply : Reply
  prior : Bool
  written : Bool
  deriving DecidableEq

def escapes : Reply → Bool
  | .raised | .uncaught => true
  | _ => false

-- A rescue converts the exception into a tag. Writes survive only the
-- transaction boundaries that the original exception did not cross.
def trace (site : CatchSite) (x : Finish) : Trace :=
  let s := save false x
  let inner := if site == .inside then s else enclosing false s
  let commit := !(site == .outside && escapes inner.reply)
  ⟨inner.reply, commit, commit && inner.kept⟩

theorem relocation (a b : CatchSite) (x : Finish) :
    trace a x = trace b x ↔ a = b ∨ escapes (save false x).reply = false := by
  cases a <;> cases b <;> cases x <;> simp [trace, save, enclosing, escapes]

-- Evaluate the RBS return only on normal completions of save! itself.
def normalValue : Reply → Option (Option Bool)
  | .success => some (some true)
  | .nilResult => some none
  | _ => none

def covers (nullable : Bool) : Prop :=
  ∀ x v, normalValue (save false x).reply = some v →
    v = some true ∨ (nullable = true ∧ v = none)

theorem nullableExact (nullable : Bool) : covers nullable ↔ nullable = true := by
  constructor
  · intro h
    exact (h .rollback none rfl).resolve_left (by decide) |>.1
  · intro h x v hv
    cases x <;> simp [save, normalValue] at hv <;> simp [hv, h]

#print axioms relocation
#print axioms nullableExact
end Sigfactory.CreateCompletion
