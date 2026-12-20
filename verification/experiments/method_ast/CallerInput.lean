import OwnedDispatch

namespace CallerInput
open Lookup OwnedDispatch Owned Substitution

-- A normal core Array#join return has definition ID 6. The bridge
-- supplies object identities local to one execution, never across boots.
structure Edge where
  producer : Evidence
  returned : Nat
  argument : Nat

def acceptsEdge (id : Nat) (e : Edge) :=
  check e.producer id && decide (e.returned = e.argument)

theorem forwarded {id : Nat} {e : Edge} (ok : acceptsEdge id e = true)
    (plain : Nat → Prop)
    (resultContract : resolve e.producer.chain = some id → plain e.returned) :
    plain e.argument := by
  simp only [acceptsEdge, Bool.and_eq_true, decide_eq_true_eq] at ok
  rw [← ok.2]
  exact resultContract (sound ok.1)

theorem throughSetter {a b : Edge} (ha : acceptsEdge 6 a = true) (hb : acceptsEdge 6 b = true)
    {c : Calls} (ok : valid c .punctuationEnd = true)
    (before after : Nat → Prop)
    (original : resolve a.producer.chain = some 6 → before a.returned)
    (edited : resolve b.producer.chain = some 6 → after b.returned)
    (w : World) (s : Text) (old : Nat) (rewrite : Text → Text) :
    let r := produce w s old (selected c.source)
    before a.argument ∧ after b.argument ∧ winners c .punctuationEnd ∧
    Exclusive w r ∧ destructive .punctuationEnd rewrite r = some (some (rewrite r.text)) ∧
    ∀ k ∈ w.live, write w.heap r.ref (rewrite r.text) k = w.heap k := by
  have h := checked ok w s old rewrite
  exact ⟨forwarded ha _ original, forwarded hb _ edited,
    h.1, h.2.1, h.2.2.1, h.2.2.2.2⟩

example : acceptsEdge 6 ⟨⟨[.body 6], 0⟩, 1, 2⟩ = false := by decide
example : acceptsEdge 6 ⟨⟨[.body 9, .body 6], 1⟩, 1, 1⟩ = false := by decide
end CallerInput

namespace CallerInput
open Lookup OwnedDispatch

-- Positions in a fixed argument list, after normal evaluation. Other
-- arguments have arbitrary identities. No splats or keyword binding.
inductive Argument where
  | result
  | other (index : Nat)
  deriving DecidableEq

def value (returned : Nat) (others : Nat → Nat) : Argument → Nat
  | .result => returned
  | .other i => others i

theorem direct (args : List Argument) (position id : Nat)
    (site : args[position]? = some .result)
    (producer : Evidence) (winner : check producer id = true)
    (returned : Nat) (others : Nat → Nat) (isString : Nat → Prop)
    (contract : resolve producer.chain = some id → isString returned) :
    ∃ obj, (args.map (value returned others))[position]? = some obj ∧ isString obj := by
  refine ⟨returned, ?_, ?_⟩
  · simp [List.getElem?_map, site, value]
  · exact forwarded (e := ⟨producer, returned, returned⟩) (id := id)
      (by simp [acceptsEdge, winner]) isString contract

example : ([Argument.other 0, .result] : List Argument)[0]? ≠ some .result := by decide
end CallerInput
