-- The simultaneous removal loop in Signatures::Writer#contracted.
-- Initial types, class lookup and method identities are fixed before removal.
import Std

namespace Withdrawal

abbrev Keys := List String

-- A named module carries the key for the same method on that module.
-- Anonymous entries of either kind and other kinds always obstruct.
-- A class below that has a contract's type for the same call carries that
-- key, and whether its type says no more than this one: the same parameters
-- and a class below the one given here. It stands while that key does.
inductive Ahead where
  | namedClass (known hasMethod : Bool)
  | namedModule (key : String)
  | narrowerClass (key : String) (within : Bool)
  | other

structure Graph where
  members : Keys
  byKey : String → Keys
  ahead : String → List Ahead := fun _ => []
  signature : String → String := fun _ => ""

def Supported (g : Graph) (s : Keys) (k : String) : Ahead → Prop
  | .namedClass known hasMethod => known = true → hasMethod = true
  | .namedModule w => w ∈ s ∧ g.signature w = g.signature k
  | .narrowerClass w within => w ∈ s ∧ within = true
  | .other => False

def permits (g : Graph) (s : Keys) (k : String) : Ahead → Bool
  | .namedClass known hasMethod => !known || hasMethod
  | .namedModule w => decide (w ∈ s) && g.signature w == g.signature k
  | .narrowerClass w within => decide (w ∈ s) && within
  | .other => false

theorem permits_iff (g : Graph) (s : Keys) (k : String) (a : Ahead) :
    permits g s k a = true ↔ Supported g s k a := by
  cases a with
  | namedClass b c => cases b <;> simp [permits, Supported]
  | _ => simp [permits, Supported]

-- A refusal persists as the table shrinks. Module lookup can lose
-- a matching type, but deletion can never introduce one.
theorem persists (g : Graph) (s t : Keys) (sub : t ⊆ s) (k : String) (a : Ahead) :
    Supported g t k a → Supported g s k a := by
  cases a with
  | namedModule w =>
    exact fun h => ⟨sub h.1, h.2⟩
  | narrowerClass w within =>
    exact fun h => ⟨sub h.1, h.2⟩
  | _ => exact id

def Closed (g : Graph) (s : Keys) : Prop :=
  ∀ k ∈ s, (∀ d ∈ g.byKey k, d ≠ k → d ∈ g.members → d ∈ s) ∧
    ∀ a ∈ g.ahead k, Supported g s k a

def keep (g : Graph) (s : Keys) (k : String) : Bool :=
  ((g.byKey k).all fun d => decide (d ≠ k → d ∈ g.members → d ∈ s)) &&
    (g.ahead k).all (permits g s k)

def round (g : Graph) (s : Keys) := s.filter (keep g s)

-- An app with thousands of keys asks for membership once for each key, so
-- the checks below also have a form that reads a hash set. Each form is
-- proved equal to its definition, and only the compiled code uses it
-- (csimp): the theorems speak of the definitions alone.
abbrev within (s : Keys) : Std.HashSet String := Std.HashSet.ofList s

theorem within_eq (s : Keys) (k : String) : (within s).contains k = decide (k ∈ s) := by
  simp [Std.HashSet.contains_ofList]

def roundIn (g : Graph) (s : Keys) : Keys :=
  let known := within g.members
  let kept := within s
  s.filter fun k =>
    ((g.byKey k).all fun d => d == k || !known.contains d || kept.contains d) &&
      (g.ahead k).all fun
        | .namedClass k h => !k || h
        | .namedModule w => kept.contains w && g.signature w == g.signature k
        | .narrowerClass w within => kept.contains w && within
        | .other => false

@[csimp] theorem round_in : @round = @roundIn := by
  funext g s
  simp only [round, roundIn, within_eq]
  congr 1
  funext k
  unfold keep
  congr 1
  · congr 1
    funext d
    by_cases a : d = k <;> by_cases b : d ∈ g.members <;> by_cases c : d ∈ s <;> simp [a, b, c]

theorem stable (g : Graph) (s : Keys) : round g s = s ↔ Closed g s := by
  simp only [round, List.filter_eq_self, keep, permits_iff, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq, Closed]

theorem preserves (g : Graph) (s t : Keys) (sub : t ⊆ s) (h : Closed g t) :
    t ⊆ round g s := by
  intro k hk
  apply List.mem_filter.mpr
  simp only [keep, permits_iff, Bool.and_eq_true, List.all_eq_true]
  refine ⟨sub hk, ?_, ?_⟩
  · exact fun d hd => decide_eq_true fun ne hm => sub ((h k hk).1 d hd ne hm)
  · exact fun a ha => persists g s t sub k a ((h k hk).2 a ha)

def run (g : Graph) (s : Keys) : Keys :=
  if _h : round g s = s then s else run g (round g s)
termination_by s.length
decreasing_by
  apply List.length_filter_lt_length_iff_exists.mpr
  simpa [round, List.filter_eq_self] using _h

def Greatest (g : Graph) (s out : Keys) : Prop :=
  out ⊆ s ∧ Closed g out ∧ ∀ t, t ⊆ s → Closed g t → t ⊆ out

theorem correct (g : Graph) (s : Keys) : Greatest g s (run g s) := by
  induction s using run.induct g with
  | case1 s h =>
    rw [run, dite_eq_left h]
    exact ⟨fun _ hx => hx, (stable g s).mp h, fun _ sub _ => sub⟩
  | case2 s h ih =>
    rw [run, dite_eq_right h]
    exact ⟨ih.1.trans (fun _ hx => (List.mem_filter.mp hx).1), ih.2.1,
      fun t sub ht => ih.2.2 t (preserves g s t sub ht) ht⟩

def accepts (g : Graph) (s out : Keys) : Bool :=
  decide (out ⊆ run g s ∧ run g s ⊆ out)

def acceptsIn (g : Graph) (s out : Keys) : Bool :=
  let ran := run g s
  let left := within ran
  let right := within out
  (out.all fun k => left.contains k) && ran.all fun k => right.contains k

@[csimp] theorem accepts_in : @accepts = @acceptsIn := by
  funext g s out
  rw [Bool.eq_iff_iff]
  simp [accepts, acceptsIn, List.subset_def]

theorem accepted (g : Graph) (s out : Keys) (h : accepts g s out = true) :
    Greatest g s out := by
  obtain ⟨left, right⟩ := of_decide_eq_true h
  obtain ⟨sub, closed, greatest⟩ := correct g s
  exact ⟨left.trans sub, fun k hk =>
    ⟨fun d hd ne hm => right ((closed k (left hk)).1 d hd ne hm),
     fun a ha => persists g out _ right k a ((closed k (left hk)).2 a ha)⟩,
    fun t ht hc => (greatest t ht hc).trans right⟩

-- Missing support and unnecessary loss must both be rejected.
#guard !accepts { members := ["a", "b"], byKey := fun _ => ["b"] } ["a"] ["a"]
#guard !accepts { members := ["a"], byKey := fun _ => [] } ["a"] []

-- Both an unsupported survivor and an unnecessary loss fail the checker.
private def wrapped : Graph where
  members := ["a", "b"]
  byKey := fun _ => []
  ahead := fun k => if k == "a" then [.namedModule "b"] else []

#guard !accepts wrapped ["a", "b"] ["a"]
#guard !accepts wrapped ["a", "b"] ["b"]
#guard !accepts { wrapped with signature := id } ["a", "b"] ["a", "b"]

-- A class below keeps the type while its own type is there and says no more.
private def below (within : Bool) (lost : Keys) : Graph where
  members := ["a", "b", "c"]
  byKey := fun k => if k == "b" then lost else []
  ahead := fun k => if k == "a" then [.narrowerClass "b" within] else if k == "c" then [.other] else []

#guard accepts (below true []) ["a", "b"] ["a", "b"]
#guard accepts (below false []) ["a", "b"] ["b"]
#guard !accepts (below false []) ["a", "b"] ["a", "b"]
#guard accepts (below true ["c"]) ["a", "b", "c"] []
#guard accepts (below true []) ["a"] []

end Withdrawal
