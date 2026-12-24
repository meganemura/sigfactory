/- What a job's perform gets, for every application.

   `K.perform_now(a)`, `K.perform_later(a)`, the same after `K.set(...)`,
   and `K.new(a)` all make one job that holds the list `a` (Core#initialize
   and job_or_instantiate). perform_now hands perform that list
   (_perform_job). A job that waits is written with Arguments.serialize and
   made anew with Arguments.deserialize, which go through the list and
   through each list and hash in it element by element, and keep which hash
   was the keywords.

   `Plain` is the values that the contract on delivered arguments types,
   and `back` what Active Job gives back for one. So the theorems here hold
   for every such `back`: what perform gets has the shape of what the call
   wrote, with `back` at each plain value (`through_queue`), and where a
   type holds what `back` gives for each plain value it holds, the type of
   the list holds the list that comes back (`typed_comes_back`). A job that
   is enqueued again, by a retry, goes the same way once more
   (`a_retry_keeps_the_type`). -/
namespace Sigfactory.JobArguments

/-- An argument: a plain value, a list, or a hash with its keys. A hash
    says whether it holds the call's keywords. -/
inductive Value (P : Type) where
  | plain (p : P)
  | list (items : List (Value P))
  | hash (keywords : Bool) (keys : List Nat) (items : List (Value P))

/-- What the queue holds: the same tree with each plain value as `kept`
    writes it. -/
inductive Kept (K : Type) where
  | plain (k : K)
  | list (items : List (Kept K))
  | hash (keywords : Bool) (keys : List Nat) (items : List (Kept K))

section
variable {P K : Type}

mutual
/-- serialize_argument, by the way it goes through lists and hashes. -/
def serialize (write : P → K) : Value P → Kept K
  | .plain p => .plain (write p)
  | .list items => .list (serializeAll write items)
  | .hash kw keys items => .hash kw keys (serializeAll write items)
/-- Arguments.serialize. -/
def serializeAll (write : P → K) : List (Value P) → List (Kept K)
  | [] => []
  | v :: rest => serialize write v :: serializeAll write rest
end

mutual
/-- deserialize_argument. -/
def deserialize (read : K → P) : Kept K → Value P
  | .plain k => .plain (read k)
  | .list items => .list (deserializeAll read items)
  | .hash kw keys items => .hash kw keys (deserializeAll read items)
/-- Arguments.deserialize. -/
def deserializeAll (read : K → P) : List (Kept K) → List (Value P)
  | [] => []
  | v :: rest => deserialize read v :: deserializeAll read rest
end

mutual
/-- The argument with `f` at each plain value, and the same shape. -/
def each (f : P → P) : Value P → Value P
  | .plain p => .plain (f p)
  | .list items => .list (eachAll f items)
  | .hash kw keys items => .hash kw keys (eachAll f items)
def eachAll (f : P → P) : List (Value P) → List (Value P)
  | [] => []
  | v :: rest => each f v :: eachAll f rest
end

mutual
/-- What comes back from the queue has the shape of what went in: the same
    places, the same keys, and the keywords as keywords. -/
theorem through_queue (write : P → K) (read : K → P) :
    ∀ v : Value P, deserialize read (serialize write v) = each (fun p => read (write p)) v
  | .plain _ => rfl
  | .list items => by simp [serialize, deserialize, each, through_queue_all write read items]
  | .hash _ _ items => by simp [serialize, deserialize, each, through_queue_all write read items]
theorem through_queue_all (write : P → K) (read : K → P) :
    ∀ vs : List (Value P), deserializeAll read (serializeAll write vs) = eachAll (fun p => read (write p)) vs
  | [] => rfl
  | v :: rest => by simp [serializeAll, deserializeAll, eachAll, through_queue write read v, through_queue_all write read rest]
end

/-- A type that sigfactory writes for an argument. An `Array[T]` holds a
    list of what `T` holds. -/
inductive Ty (P : Type) where
  | of (holds : P → Prop)
  | array (element : Ty P)

mutual
def Holds : Ty P → Value P → Prop
  | .of h, .plain p => h p
  | .array t, .list items => HoldsAll t items
  | _, _ => False
def HoldsAll : Ty P → List (Value P) → Prop
  | _, [] => True
  | t, v :: rest => Holds t v ∧ HoldsAll t rest
end

/-- The type of what comes back: `back` of each plain class. -/
def backTy (back : (P → Prop) → (P → Prop)) : Ty P → Ty P
  | .of h => .of (back h)
  | .array t => .array (backTy back t)

mutual
/-- Where `back h` holds what the queue gives back for each value that `h`
    holds, the type of what comes back holds what comes back. -/
theorem typed_comes_back (f : P → P) (back : (P → Prop) → (P → Prop))
    (sound : ∀ h p, h p → back h (f p)) :
    ∀ (t : Ty P) (v : Value P), Holds t v → Holds (backTy back t) (each f v)
  | .of h, .plain p, held => by simpa [Holds, backTy, each] using sound h p (by simpa [Holds] using held)
  | .array t, .list items, held => by
      simpa [Holds, backTy, each] using typed_comes_back_all f back sound t items (by simpa [Holds] using held)
  | .of _, .list _, held => by simp [Holds] at held
  | .of _, .hash _ _ _, held => by simp [Holds] at held
  | .array _, .plain _, held => by simp [Holds] at held
  | .array _, .hash _ _ _, held => by simp [Holds] at held
theorem typed_comes_back_all (f : P → P) (back : (P → Prop) → (P → Prop))
    (sound : ∀ h p, h p → back h (f p)) :
    ∀ (t : Ty P) (vs : List (Value P)), HoldsAll t vs → HoldsAll (backTy back t) (eachAll f vs)
  | _, [], _ => by simp [eachAll, HoldsAll]
  | t, v :: rest, held => by
      have parts : Holds t v ∧ HoldsAll t rest := by simpa [HoldsAll] using held
      simpa [eachAll, HoldsAll] using
        And.intro (typed_comes_back f back sound t v parts.1) (typed_comes_back_all f back sound t rest parts.2)
end

/-- A type that the queue gives back as itself still holds after any
    number of turns, so a retry needs no type of its own. -/
theorem a_retry_keeps_the_type (f : P → P) (h : P → Prop) (same : ∀ p, h p → h (f p)) (n : Nat) (p : P) (held : h p) :
    h (Nat.repeat f n p) := by
  induction n with
  | zero => simpa [Nat.repeat] using held
  | succ n ih => simpa [Nat.repeat] using same _ ih

end

/-- What the conformance saw by one way. -/
inductive Seen where
  | asModelled
  | other
  deriving DecidableEq

def agrees (ways : List Seen) : Bool := ways.length == 7 && ways.all (fun way => decide (way = .asModelled))

theorem agrees_sound (ways : List Seen) (h : agrees ways = true) : ∀ way ∈ ways, way = .asModelled := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.JobArguments
