---
title: "sigfactory Case 6: What a proof rests on"
---

::: summary In this chat
Two things can both be "proved" and still not weigh the same, because they rest on different ground. We ask Lean what a proof rests on, put all the proofs of sigfactory in one list, and show how to run them yourself.
:::

## 1. Let's cheat

**Sora**: If Lean accepts it, can I really trust all of it?

**Haru**: Let's cheat. We "prove" that every price is below 0.

```lean
theorem free (price : Nat) :
    price < 0 := by
  sorry
```

```
warning: declaration uses `sorry`
```

**Sora**: That is the `sorry` warning from [chat 11 (reading Lean theorems)](reading-lean.md).

**Haru**: One more. An **axiom** says "take this as true, without a proof".

```lean
axiom always_sunny : 1 = 2

theorem impossible : 2 + 2 = 5 := by
  have := always_sunny
  omega
```

**Sora**: That is nonsense. What does Lean say this time?

**Haru**: Nothing.

**Sora**: What?

**Haru**: "If 1 = 2, then 2 + 2 = 5" is not wrong. What is wrong is the ground it stands on.

## 2. Ask for the ground

**Haru**: You can ask Lean: "what does this theorem use without a proof?"

::: pin
```lean
#print axioms free
#print axioms impossible
```
```
'free' depends on axioms: [sorryAx]
'impossible' depends on axioms:
[always_sunny, propext, Quot.sound]
```
:::

**Sora**: `sorryAx` is the `sorry`. And it caught `always_sunny`.

**Sora**: What are `propext` and `Quot.sound`?

**Haru**: Axioms that come with Lean. With `Classical.choice`, they are the three that you see most. A great many proofs in Lean rest on these three.

::: unpin
:::

**Haru**: Let's ask about the theorem of [withdrawal](take-types-back.md), and about the real theorem behind [your code](your-code-in-lean.md).

```
'Removal.run_is_greatest' depends on
axioms: [propext, Classical.choice,
Quot.sound]

'Sigfactory.CoreRuby.
  inferIvarType_sound'
depends on axioms: [propext,
Classical.choice, Quot.sound]
```

**Sora**: Only the usual three!

**Haru**: +👍

## 3. Another kind of ground

**Haru**: To be honest, sigfactory also has some that rest on other ground. This theorem is from the contract for the gem Devise.

::: pin
```lean
theorem current_user_is_optional :
    runtime "current_user" =
      .optionalModel := by
  native_decide
```
```
… depends on axioms: [propext,
 Classical.choice, Quot.sound,
 ….native_decide.ax_1_1]
```
:::

**Sora**: There is a stranger at the end.

**Haru**: `native_decide` says "compile it, and compute the answer fast". The last line marks that we trust that answer without a proof.

**Sora**: Is that different from `decide +kernel` in [a contract](prove-a-contract.md)?

**Haru**: There, the **kernel** of Lean computes it. The kernel is the small core of Lean that checks each step of a proof.
With `native_decide`, you also trust the compiler, which is much larger.

**Haru**: The checking of the sample shop app in [checking results](check-the-answer.md) is like that too. The command `#guard` runs the function without the kernel.

| How | What you trust |
| --- | --- |
| A normal proof, `decide +kernel` | The kernel and the usual axioms |
| `native_decide`, `#guard` | Also the compiler of Lean, and what runs its code |
| Run the real thing and compare | Only the cases you tried |

**Sora**: All of them help, but they do not weigh the same.

::: unpin
:::

## 4. People read the claim

**Sora**: So if the ground is clean, I can relax?

**Haru**: One thing is left. In [chat 11 (reading Lean theorems)](reading-lean.md), Lean checked the proof. What was left for us to read?

**Sora**: "People read the claim."

**Haru**: And they read every "if" with care. What if a premise can never hold?

**Sora**: Then... the theorem fits nothing. You have a proof, and it is empty.

**Haru**: It really happened. When we wrote the theorem behind [your code](your-code-in-lean.md), one premise was too strong. No run of any code could meet it, and Lean still accepted the proof.
We noticed it when we read the theorem again. Now the premise speaks only about the places that are really in the program.

**Sora**: Lean checks that it is right. People check that it means something.

**Haru**: :nod:

## 5. All of it in one place

**Haru**: Let's take the table of [chat 12 (what is proved)](what-is-proved.md), and add what we saw in these case studies.

::: pin
| Proved in Lean | About which world |
| --- | --- |
| For many contracts, the type fits what the method answers | The model of that contract |
| After taking types back, what is left is the largest closed list | Any list |
| The checker of the answers misses no mistake | Any list |
| An argument that is only passed on has the type of the next place | A model of methods. Off by default |
| The rules for instance variables and return values, as written in Lean | Small Ruby. An experiment |
:::

::: pin
| Not proved | What we have instead |
| --- | --- |
| The model matches the real Rails | People read the code, and we run the real one |
| The types of the other contracts | We run the real one and hold the results against a model |
| The facts of the app are read correctly | Tests |
| Ruby code is read correctly into the form of a model | Tests, and checked answers |
| The Ruby rules that normally choose the types of your own code | Tests and probes |
| The `interface` rule in [chat 9 (argument types)](what-it-needs.md) | Tests |
| The RBS parser and the type checker | We trust them |
| The RBS of your app | Lean does not see it |
:::

**Sora**: So if someone asks me "what does sigfactory prove in Lean?"...

**Sora**: "That the rules are right that choose the types of contracts, take them back, and check what is written. And for many contracts, that the type fits what the model answers. Between the model and the real thing, it runs the real thing."

**Haru**: +🎉

::: unpin
:::

## 6. Run it yourself

**Haru**: The code of these case studies is one file.

- [Run it in your browser](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean). There is nothing to install.
- If you have [Lean](https://lean-lang.org/install/), run this in the repository of sigfactory.

```
$ lean \
  docs/learn/examples/proofs.lean
$ lean \
  verification/lean/Withdrawal.lean
```

**Haru**: The first one prints the answers of `#eval` and `#print axioms`. The second one is the real file behind [withdrawal](take-types-back.md). If it says nothing, it passed.

**Sora**: I will change a number in a theorem and watch Lean refuse it.

**Haru**: That is good practice.

::: summary What Sora learned
- `#print axioms` shows what a theorem uses without a proof. A `sorry` always shows up there.
- `native_decide` and `#guard` also trust the compiler of Lean. They rest on more than a normal proof does.
- A theorem with a premise that can never hold is empty. Noticing that is a job for people.
- Say what is proved together with the world it is about.
:::

**Haru**: That was the last case study. For more, there is [the document on verification](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md), and there are [the Lean files](https://github.com/meganemura/sigfactory/tree/main/verification/lean).

**Sora**: I like the word "proved" more than I did before.

**Sora**: :thanks:

**Haru**: :thanks:
