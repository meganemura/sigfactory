import RegistryResults
import RegistryToggle
import RegistryColumn
import RegistryColumnValues

namespace Withdrawal.RegistryShape

inductive Kind where
  | increment | decrement | toggle | toggleBang
  | incrementBang | decrementBang | updateColumn (touch : Bool)
  | updateColumns (types : List (String × String)) (touch : Bool)
  | assignment (write : Write) (inputs : Assignments)

def rule : Kind → Rule
  | .increment => increment
  | .decrement => { increment with name := "decrement" }
  | .toggle => toggle
  | .toggleBang => toggleBang
  | .incrementBang => incrementBang
  | .decrementBang => decrementBang
  | .updateColumn touch => updateColumn touch
  | .updateColumns types touch => updateColumns types touch
  | .assignment w a => assignment w a

structure Entry where
  model : Model
  kind : Kind

def key (x : Entry) := x.model.owner ++ "#" ++ (rule x.kind).name

-- Compare nested lists, preserving definition count and overload order.
def checkAll (e : Emission.Evidence) (out results : Keys) (entries : List Entry) :=
  entries.all fun x =>
    decide (key x ∈ out) && decide (key x ∉ e.declared) &&
    decide (key x ∈ results) &&
    e.written (key x) == [(rule x.kind).overloads x.model]

def checkIn (e : Emission.Evidence) (out results : Keys) (entries : List Entry) :=
  let kept := within out
  let declared := within e.declared
  let result := within results
  entries.all fun x =>
    kept.contains (key x) && !declared.contains (key x) && result.contains (key x) &&
    e.written (key x) == [(rule x.kind).overloads x.model]

@[csimp] theorem check_in : @checkAll = @checkIn := by
  funext e out results entries
  simp [checkAll, checkIn]

-- Completeness is relative to the supplied entries and their model facts.
theorem checkAll_iff (e : Emission.Evidence) (out results : Keys) (xs : List Entry) :
    checkAll e out results xs = true ↔
    ∀ x ∈ xs, key x ∈ out ∧ key x ∉ e.declared ∧ key x ∈ results ∧
      e.written (key x) = [(rule x.kind).overloads x.model] := by
  simp only [checkAll, List.all_eq_true, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, and_assoc]

-- Every accepted assignment entry has all expected arms at their exact
-- positions. The length excludes extra arms after the last expected one.
theorem assignment_complete (e : Emission.Evidence) (out results : Keys) (xs : List Entry)
    (h : checkAll e out results xs = true) (m : Model) (w : Write) (a : Assignments)
    (mem : ⟨m, .assignment w a⟩ ∈ xs) :
    ∃ arms, e.written (m.owner ++ "#" ++ (assignment w a).name) = [arms] ∧
      arms.length = (if (fields m a).isEmpty then 2 else 3) + (if a.permitted then 1 else 0) ∧
      ∀ i : Nat, arms[i]? = ((assignment w a).overloads m)[i]? := by
  have exactOutput := ((checkAll_iff ..).mp h _ mem).2.2.2
  refine ⟨(assignment w a).overloads m, exactOutput, ?_, fun _ => rfl⟩
  cases w <;> simp only [assignment, List.length_append, arm_count, permittedArm_length]

private def acceptsUpdate (arms : List String) (permitted := false) :=
  let e : Emission.Evidence := ⟨fun _ => [], [], fun _ => [arms], fun _ => []⟩
  let keys := ["Item#update"]
  let a : Assignments := ⟨[("id", "::Integer")], [], [], permitted, []⟩
  checkAll e keys keys [⟨⟨"Item", ["id"], [], []⟩, .assignment .update a⟩]

private def kwArm := "(?id: ::Integer) -> bool?"
private def recArm := "({ ?id: ::Integer } attributes) -> bool?"
private def hashArm := "(::Hash[::String, untyped] attributes) -> bool?"

private def paramsArm := "(::ActionController::Parameters attributes) -> bool?"

#guard acceptsUpdate [kwArm, recArm, hashArm, paramsArm] true
#guard !acceptsUpdate [kwArm, recArm, hashArm] true
#guard !acceptsUpdate [kwArm, recArm, hashArm, paramsArm] false
#guard !acceptsUpdate [kwArm, recArm, paramsArm, hashArm] true
#guard !acceptsUpdate [kwArm, recArm, hashArm, paramsArm, paramsArm] true
#guard acceptsUpdate [kwArm, recArm, hashArm]
#guard !acceptsUpdate [kwArm, hashArm]
#guard !acceptsUpdate [kwArm, recArm, recArm, hashArm]
#guard !acceptsUpdate [recArm, kwArm, hashArm]
#guard !acceptsUpdate [kwArm, recArm, "(::Hash[::Symbol, untyped] attributes) -> bool?"]

open Candidates in
theorem verified (c : Context) (rs : List Row) (g : Graph) (e : Emission.Evidence)
    (initial out direct results : Keys) (result : RegistryResults.ResultOf) (xs : List Entry)
    (h : checks c rs g initial = true)
    (em : Emission.checkOn g e initial out direct = true)
    (reg : RegistryResults.checkOn g e result results = true)
    (shapes : checkAll e out results xs = true) :
    Greatest g initial out ∧
    ∀ x ∈ xs, key x ∈ out ∧ key x ∉ e.declared ∧
      e.written (key x) = [(rule x.kind).overloads x.model] ∧
      ∃ r ∈ rs, Authorized c r ∧ r.key = key x ∧
        ∃ contract t, e.parse (Candidates.assembled (Candidates.held c rs) (key x) r.signature) = [contract] ∧ result contract = some t ∧
          ∀ sig ∈ (rule x.kind).overloads x.model, result sig = some t := by
  obtain ⟨best, preserved⟩ := RegistryResults.verified_on c rs g e initial out direct results result h em reg
  refine ⟨best, ?_⟩
  intro x hx
  obtain ⟨kept, own, checked, exactOutput⟩ := (checkAll_iff ..).mp shapes x hx
  obtain ⟨r, member, ok, same, contract, first, rest, t, parsed, written, ret, all⟩ :=
    preserved (key x) checked kept own
  refine ⟨kept, own, exactOutput, r, member, ok, same, contract, t, parsed, ret, ?_⟩
  rw [exactOutput] at written
  simpa only [List.cons.inj written |>.1] using all

-- Same-result mutations must fail even if result preservation holds.
private def acceptsExample (defs : List (List String)) :=
  let e : Emission.Evidence := ⟨fun _ => [], [], fun _ => defs, fun _ => []⟩
  let keys := ["Item#increment"]
  checkAll e keys keys [⟨⟨"Item", ["id"], [], []⟩, .increment⟩]

private def exampleType := "(:id | ::String attribute, ?untyped by) -> ::Item"
#guard acceptsExample [[exampleType]]
#guard !acceptsExample []
#guard !acceptsExample [[]]
#guard !acceptsExample [[exampleType, exampleType]]
#guard !acceptsExample [[exampleType], [exampleType]]
#guard !acceptsExample [["(:id | ::String attribute) -> ::Item"]]
#guard !acceptsExample [["(:id | :fake | ::String attribute, ?untyped by) -> ::Item"]]

end Withdrawal.RegistryShape
