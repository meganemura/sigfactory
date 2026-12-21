import ConstantSnapshot
import RescueSiblings
namespace Sigfactory.RescueLookup
open ConstantSnapshot RescueSiblings RescueOrder MixinAlias

def target (env : Env) (slots : List String) (id : String → Nat) :=
  (lookup env slots).map (fun hit => id hit.2)

def review (env : Env) (left right : List String) (id : String → Nat)
    (parent : Nat → Option Nat) : Bool :=
  match target env left id, target env right id with
  | some a, some b => a != b && parent a == parent b && (parent a).isSome
  | _, _ => false

theorem reuse (env now : Env) (left right : List String) (id : String → Nat)
    (parent : Nat → Option Nat) (ok : review env left right id parent = true)
    (same : ∀ s ∈ deps env left ++ deps env right, now s = env s)
    (path : Nat → List Nat) (k : Nat) (chain : Chain parent (path k))
    (pre post : List Clause) (u v : Nat) :
    ∃ a b, target now left id = some a ∧ target now right id = some b ∧
      first k (pre ++ clause path a u :: clause path b v :: post) =
      first k (pre ++ clause path b v :: clause path a u :: post) := by
  have l := stable env now left (fun s h => same s (List.mem_append_left _ h))
  have r := stable env now right (fun s h => same s (List.mem_append_right _ h))
  unfold review target at ok
  unfold target
  rw [l, r]
  split at ok <;> try contradiction
  rename_i a b ha hb
  simp at ok
  exact ⟨a, b, ha, hb, preserve parent path k chain pre post a b u v ok.1.1 ok.1.2⟩

#print axioms reuse
end Sigfactory.RescueLookup
