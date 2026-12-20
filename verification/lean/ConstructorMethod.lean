import ConstructorSource

namespace Sigfactory.ConstructorMethod
open ConstructorInventory ConstructorPath ConstructorSource

def key := "GitBranchnameGenerator#initialize"
def typ := "::String | nil"
def slots := [("username", typ), ("doc_path", typ)]
def signature := "(username: " ++ typ ++ ", doc_path: " ++ typ ++ ") ?{ (?) -> untyped } -> void"

structure Evidence where
  settled : Bool
  rounds : List (List (String × String))
  saved : List (String × String)
  definitions : List (String × List String)
  deriving DecidableEq

def expected : Evidence := ⟨true, [slots, slots], slots, [(key, [signature])]⟩

-- The pinned body has two plain writes. A block can be supplied but is
-- never called. The last assignment evaluates to docPath. RBS void
-- discards this result and does not claim that Ruby returns nil.
structure State where
  user : Value
  path : Value
  yields : Nat
  result : Value

def run (f : Frame Value) (_block : Option (Value → Value)) (s : State) : State :=
  ⟨f.username, f.docPath, s.yields, f.docPath⟩

def Verified (sites : List Located) (names : List String) (target : Located)
    (audit : List Event) (e : Evidence) : Prop :=
  e = expected ∧
  (∀ u d, (∃ present g r, arguments present g r = some (u,d)) ↔ nullable u ∧ nullable d) ∧
  ∀ (rewrite : Frame Value → Frame Value) (values : Located → Value × Value)
    (present : Bool) (g r : Cell), arguments present g r = some (values target) →
    ∀ c ∈ sites, ∀ f : Frame Value,
    audit.foldl (transfer rewrite) ⟨encode names c, (values c).1, (values c).2⟩ = f →
    ∀ block before after,
    ArgumentBinding.callStep params f.shape (run f block) before = .ran after →
    c = target ∧ nullable f.username ∧ nullable f.docPath ∧
    after.user = f.username ∧ after.path = f.docPath ∧
    after.yields = before.yields ∧ after.result = f.docPath

theorem verified (sites : List Located) (names : List String) (target : Located)
    (audit : List Event) (e : Evidence)
    (a : sites.filter (compatible names) = [target])
    (b : sites.filter localFit = [target])
    (safe : Event.escape ∉ audit) (checked : e = expected) :
    Verified sites names target audit e := by
  refine ⟨checked, ConstructorSource.range, ?_⟩
  intro rewrite values present g r normal c hc f path block before after ran
  obtain ⟨same, hu, hd⟩ := selectedInputs sites names target a b audit safe
    rewrite nullable values (ConstructorSource.bounds present g r _ normal) c hc f path (run f block) before after ran
  unfold ArgumentBinding.callStep at ran
  split at ran
  · injection ran with h
    subst after
    exact ⟨same, hu, hd, rfl, rfl, rfl, rfl⟩
  · contradiction

end Sigfactory.ConstructorMethod
