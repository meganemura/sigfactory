/- What `fetch`, `read`, `write`, `exist?`, and `delete` of a cache store
   give, for every run of calls, on the memory store and on the null store.

   A store keeps an entry by key: a value, which may be nil, and whether its
   time has run out. The null store keeps none, and says that it wrote each.
   Both are asked outside a local cache, inside which the null store keeps
   what was written until the request ends.
   Ruby decodes what one run saw. -/
namespace Sigfactory.CacheCalls

inductive Store where
  | memory
  | null
  deriving DecidableEq

inductive Key where
  | a
  | b
  deriving DecidableEq

/-- A value of the application's, or nil. -/
inductive Value where
  | nothing
  | one
  | two
  deriving DecidableEq

structure Entry where
  value : Value
  live : Bool

abbrev Kept := Key → Option Entry

inductive Call where
  | read (key : Key)
  | exist (key : Key)
  | delete (key : Key)
  | write (key : Key) (value : Value)
  /-- `write` with `unless_exist: true`. -/
  | writeNew (key : Key) (value : Value)
  /-- `fetch` with a block that gives the value. -/
  | fetch (key : Key) (value : Value)
  /-- The same with `skip_nil: true`. -/
  | fetchSome (key : Key) (value : Value)
  /-- The time of every entry runs out. -/
  | wait

/-- What a call gave: a value, with whether the block ran, or true or
    false. -/
inductive Gave where
  | value (value : Value) (ran : Bool)
  | answer (yes : Bool)
  | nothing
  deriving DecidableEq

def put (kept : Kept) (key : Key) (entry : Option Entry) : Kept :=
  fun other => if other = key then entry else kept other

/-- The null store drops what it is given. -/
def store : Store → Kept → Key → Value → Kept
  | .memory, kept, key, value => put kept key (some ⟨value, true⟩)
  | .null, kept, _, _ => kept

/-- The value that is there and has not run out. -/
def held (kept : Kept) (key : Key) : Option Value :=
  (kept key).bind fun entry => if entry.live then some entry.value else none

/-- `read` and `fetch` drop an entry that has run out. -/
def swept (kept : Kept) (key : Key) : Kept :=
  if (held kept key).isSome then kept else put kept key none

def step (kind : Store) (kept : Kept) : Call → Kept × Gave
  | .read key => (swept kept key, .value ((held kept key).getD .nothing) false)
  | .exist key => (kept, .answer (held kept key).isSome)
  | .delete key => (put kept key none, .answer (kept key).isSome)
  | .write key value => (store kind kept key value, .answer true)
  | .writeNew key value =>
    if (held kept key).isSome then (kept, .answer false) else (store kind kept key value, .answer true)
  | .fetch key value =>
    match held kept key with
    | some there => (kept, .value there false)
    | none => (store kind (swept kept key) key value, .value value true)
  | .fetchSome key value =>
    match held kept key with
    | some there => (kept, .value there false)
    | none => (if value = .nothing then swept kept key else store kind (swept kept key) key value, .value value true)
  | .wait => (fun key => (kept key).map fun entry => { entry with live := false }, .nothing)

def run (kind : Store) : Kept → List Call → List Gave
  | _, [] => []
  | kept, call :: rest => let (after, gave) := step kind kept call; gave :: run kind after rest

def empty : Kept := fun _ => none

/-- `exist?`, `delete`, and `write` give true or false on either store. -/
theorem questions_give_a_boolean (kind : Store) (kept : Kept) (key : Key) (value : Value) :
    (∃ yes, (step kind kept (.exist key)).2 = .answer yes) ∧ (∃ yes, (step kind kept (.delete key)).2 = .answer yes) ∧
    (∃ yes, (step kind kept (.write key value)).2 = .answer yes) ∧ (∃ yes, (step kind kept (.writeNew key value)).2 = .answer yes) := by
  refine ⟨⟨_, rfl⟩, ⟨_, rfl⟩, ⟨_, rfl⟩, ?_⟩
  simp only [step]
  split <;> exact ⟨_, rfl⟩

/-- `fetch` gives the value of its block exactly where the block ran, and
    else the value that is there. So its type is the block's joined with the
    one of whatever was written under the key. -/
theorem fetch_gives_the_kept_value_or_the_blocks (kind : Store) (kept : Kept) (key : Key) (value : Value) :
    (step kind kept (.fetch key value)).2 = .value value true ∧ held kept key = none ∨
    ∃ there, (step kind kept (.fetch key value)).2 = .value there false ∧ held kept key = some there := by
  cases h : held kept key with
  | none => left; simp [step, h]
  | some there => right; exact ⟨there, by simp [step, h], rfl⟩

/-- `read` gives nil for no entry and for a nil that was written. -/
theorem read_gives_nil (kind : Store) (kept : Kept) (key : Key) (h : held kept key = none ∨ held kept key = some .nothing) :
    (step kind kept (.read key)).2 = .value .nothing false := by
  rcases h with h | h <;> simp [step, h]

/-- What was written on the memory store is there for the next call. -/
theorem memory_keeps (kept : Kept) (key : Key) (value : Value) : held (step .memory kept (.write key value)).1 key = some value := by
  simp [step, store, held, put]

theorem null_step_keeps_nothing (kept : Kept) (h : ∀ key, kept key = none) (call : Call) : ∀ key, (step .null kept call).1 key = none := by
  intro key
  cases call <;> simp [step, store, held, swept, put, h]

/-- The null store keeps nothing, so each `fetch` on it runs its block,
    outside a local cache. -/
theorem null_fetch_runs_the_block (calls : List Call) (key : Key) (value : Value) :
    (step .null (calls.foldl (fun kept call => (step .null kept call).1) empty) (.fetch key value)).2 = .value value true := by
  have none_there : ∀ (calls : List Call) (kept : Kept), (∀ key, kept key = none) →
      ∀ key, calls.foldl (fun kept call => (step .null kept call).1) kept key = none := by
    intro calls
    induction calls with
    | nil => intro _ h; exact h
    | cons call rest ih => intro kept h; exact ih _ (null_step_keeps_nothing kept h call)
  have nothing := none_there calls empty (fun _ => rfl) key
  generalize calls.foldl (fun kept call => (step .null kept call).1) empty = kept at nothing ⊢
  simp [step, held, nothing]

/-- What the conformance saw: the store, the calls, and what each gave. -/
def agrees (seen : List (Store × List Call × List Gave)) : Bool :=
  !seen.isEmpty && seen.all fun row => decide (row.2.2 = run row.1 empty row.2.1)

theorem agrees_sound (seen : List (Store × List Call × List Gave)) (h : agrees seen = true) : ∀ row ∈ seen, row.2.2 = run row.1 empty row.2.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.CacheCalls
