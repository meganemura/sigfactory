---
title: "RBS × Lean 3: What does “no axioms” tell us?"
---

::: summary In this chat
Inspect the badge proof, then compare a branch theorem in sigfactory with its goal for application signatures.
:::

## 1. Can we hand out the badges?

**Mina**: Our festival badge returns `"Paid"` if someone paid and `nil` otherwise. We [checked the return type](weaker-premises.md). What did we take on trust?

**Haru**: An axiom is a statement Lean accepts without a proof. At the end of the [badge code](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean), we can look through all the theorems `captionFits` used to see which axioms they depend on.

```lean
#print axioms captionFits
```

```
'Badge.captionFits' does not depend on any axioms
```

**Mina**: No axioms! So nobody who still owes us money can get a “Paid” badge?

**Haru**: Swap the branches. Someone who hasn't paid gets text, and text still fits `String?`. We proved a property of the kind of value `pick` selects. The theorem says nothing about who gets the label or whether the Ruby code behaves like our model.

**Mina**: I tried `paid ? nil : "Paid"`. Steep accepted it, but `caption(false)` returned `"Paid"`. Can we require text if and only if the person paid?

```lean
def paidOnly (b : Bool) (result : Kind) : Prop :=
  result = .text ↔ b = true

example (b : Bool) : paidOnly b (pick b .text .absent) := by
  cases b <;> simp [paidOnly, pick]

example : ¬ paidOnly false (pick false .absent .text) := by
  simp [paidOnly, pick]
```

**Haru**: The symbol `↔` means the claim goes both ways. In the first example, `cases` splits on payment and `simp` simplifies each case using the definitions. The second proves that swapping the branches breaks the rule for an unpaid guest. Even this leaves the actual words on the badge unchecked.

## 2. As many branches as we need

**Mina**: Now we also ask about membership at the desk. Do we redo the proof for each new question?

**Haru**: Look at [sigfactory’s branch proof](https://github.com/meganemura/sigfactory/blob/main/verification/lean/BranchReturn.lean). Each question leads to another question or an answer. That makes a tree. Each endpoint is a leaf. The theorem `result_is_leaf` works for any finite tree of these choices.

**Mina**: Our [first theorem](reuse-a-theorem.md) said “left or right.” Here the result is one of the leaves. Even if one leaf is a number?

**Haru**: Yes. The next theorem, `result_covered`, adds a premise called `verified`. Every leaf must fit an allowed type. Here’s the last line of the proof.

```lean
(List.all_eq_true.mp verified) _ (result_is_leaf choices tree)
```

**Mina**: We apply what we know about every leaf to the one we reached. If a leaf is a number and numbers aren't allowed, we can't supply that premise.

## 3. When a signature becomes a theorem

**Mina**: If I open an app’s RBS file, can I read the proof too?

**Haru**: That’s [sigfactory’s goal](https://github.com/meganemura/sigfactory/blob/main/docs/goals.md#the-ideal-for-derived-types). Imagine a method that just reads the text stored on a badge. What could we reuse across apps?

**Mina**: A rule that says a reader can return the type of the value it reads. What we store depends on the app.

**Haru**: Right. The idea is to keep the trusted foundation small. We take the RBS declarations for Ruby’s core and standard library as axioms. For each code pattern, like a reader, the aim is to prove a rule once in Lean and reuse it. A proved rule needs no Lean axiom declaration of its own.

**Mina**: Then we add facts from the running app and the exact gem versions it has locked.

**Haru**: The aim is for each derived signature to be a theorem with evidence another person or agent can check.

**Mina**: Where do we get stuck today?

**Haru**: Ruby’s core alone can't tell us how keys passed to Rails’ `where` relate to table columns. Today we also rely on contracts about Rails behavior. Even a derived signature can depend on assumptions. Agent-written signatures are a separate category. Writing one doesn't establish its claim.

::: summary What Mina learned
- After checking the axioms, read the conclusion and premises. Look for evidence that the model matches the code.
:::

**Haru**: [Trace the assumptions behind a signature in the case studies](what-proofs-rest-on.md).
