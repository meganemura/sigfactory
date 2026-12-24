---
title: "More Lean · Extra 5: Your own code in Lean"
---

::: summary In this chat
The types of your own code are still mostly tested. To bring them closer to a proof, we are trying something: translate Ruby into a small language, and let Lean read that. Lean can even say "we do not know what happens here".
:::

## 1. One model, not one per rule

**Sora**: There were many rules for my own code. Return values, instance variables...

**Haru**: If each rule had a model of its own, we would write "this is how Ruby works" again and again. Each copy is one more chance for a mistake.

**Haru**: So we make one small language that holds what Ruby does.

```mermaid
flowchart TB
  A["Ruby code"] -->|"translate (tests)"| B["Small Ruby"]
  B -->|"rule (proof)"| C["Type of an instance variable"]
```

**Sora**: You split it into the translation and the rule.

## 2. A small Ruby

**Haru**: The real one is large, so here is a much smaller one. Its world has one instance variable, `@used`.

::: pin
```lean
inductive Code where
  | write (kind : Kind)
      -- @used = 0
  | both (first next : Code)
      -- one, then the next
  | either (yes no : Code)
      -- if and else
  | anything
      -- eval(text)
```
:::

**Sora**: A `Kind` is an integer, a string, or `nil`. What is `anything`?

**Haru**: "We do not know what happens." `eval(text)` runs a string as code, and nobody knows what is in `text`.

**Haru**: Next, how the code runs. Read `Runs code before after` as "running `code` can take `@used` from `before` to `after`".

```lean
inductive Runs :
    Code → Kind → Kind → Prop where
  | write :
      Runs (.write kind) before kind
  | both : Runs a before mid →
      Runs b mid after →
      Runs (.both a b) before after
  -- if and else: either way can run
  -- (left out)
  | anything :
      Runs .anything before after
```

**Sora**: After a `write`, it is the value we wrote, whatever was there before. After `anything`... any value at all!

::: big
Anything
can happen
:::

**Haru**: In the real research, we call it `havoc`. If a model says "it probably does nothing", the model lies. So we write down the worst case.

::: unpin
:::

## 3. The rule and the theorem

**Haru**: The rule only collects the kinds that are written. Where it sees `anything`, it gives up.

::: pin
```lean
def kinds :
    Code → Option (List Kind)
  | .write kind => some [kind]
  | .both a b =>
      do return (← kinds a)
        ++ (← kinds b)
  | .either a b =>
      do return (← kinds a)
        ++ (← kinds b)
  | .anything => none
```
```lean
theorem kinds_hold (code : Code)
    (found : List Kind)
    (typed :
      kinds code = some found)
    (run : Runs code before after) :
    after ∈ found
```
:::

**Sora**: The rule says "collect from both and join them. If one gives up, give up."

**Sora**: And the theorem: "if the rule finds a type, and the code runs, then the value in `@used` is one of the kinds it found".

**Haru**: Perfect.

**Sora**: What about `anything`?

**Haru**: Then `kinds` gives `none`, so "if the rule finds a type" does not hold. The theorem says nothing, and we write no type.

**Sora**: What if somebody makes a rule that overlooks `anything`, and writes a type?

**Haru**: Then the theorem cannot be proved, because after `anything` the value can be of any kind.

::: big accent
Overlook it,
and no proof
:::

::: unpin
:::

## 4. Run the real one

**Haru**: The real small Ruby also has classes, method calls, loops, and modules that you mix in. I translated a few pieces of Ruby and asked for the type of `@used` in `Coupon`. Each one has `@used = 0` in `initialize`.

::: pin
| What else is in the code | What Lean answers |
| --- | --- |
| A method that calls `puts "a"` | Integer |
| A method that writes `@used = "many"` | Integer or string |
| A class below, `GiftCoupon`, that writes a string | Integer or string |
| A method that calls `eval(text)` | No answer |
| A method that calls `send(name)` | No answer |
| `eval(text)` in another class, `Till` | No answer |
:::

**Sora**: It even looks at the class below.

**Sora**: But the last one? `Till` has nothing to do with `Coupon`.

**Haru**: The code in that `eval` could open `Coupon` and change it.

**Sora**: Oh, because "anything can happen".

**Sora**: :think:

**Sora**: Then one `eval` makes my whole app `untyped`!

**Haru**: It does. An `eval` always stays "anything can happen".

**Sora**: What about a call of a library method? Its code is not in my app either.

**Haru**: As it stands, that is "anything can happen" too. But there we can add a premise with a name, such as "a call of a library does not change the classes or the instance variables of the app".

**Haru**: A premise with a name becomes an "if" of the theorem. So we can see which type relies on which premise.

::: note
Each answer of the theorem also holds `nil`, because an instance variable that nothing has written yet reads as `nil`. I left it out of the table.
:::

::: unpin
:::

## 5. How far is it?

**Sora**: When this is done, can you say that the types of my code are proved?

**Haru**: For the rules written in Lean, yes. But it is not done, and we will still have to trust some parts.

::: pin
| Part | Today |
| --- | --- |
| The rules for instance variables and return values, as written in Lean | Proved on small Ruby |
| The rules in Ruby that sigfactory normally uses | Tests |
| Making a new object | Small Ruby cannot do it yet |
| That no variable is read before it is written | Lean does not check it. Ruby rules and tests |
| The translation from Ruby to small Ruby | Tests |
| The type of an expression, like `total` in `@used = total` | We trust the type checker. It is an "if" of the theorem |
| Premises with a name | Not proved. We record which types rely on them |
| Other rules, such as arguments and arrays | Tests |
:::

**Haru**: sigfactory has switches that use this. They are for experiments, and off by default. You also have to build the Lean program yourself.

**Haru**: When they are on, sigfactory keeps a type only when Lean gives the same answer. Only the `nil` of a variable that nothing has written yet is not compared.

**Sora**: Can Lean add a new type?

**Haru**: No, it only takes types back. If the Lean program cannot be found, the types are taken back too. They do not stay.

**Sora**: When in doubt, `untyped`. As always.

**Haru**: :nod:

::: unpin
:::

::: note
The real one is [CoreRuby.lean](https://github.com/meganemura/sigfactory/blob/main/verification/lean/CoreRuby.lean), and [translator.rb](https://github.com/meganemura/sigfactory/blob/main/verification/semantics/translator.rb) does the translation.
:::

::: summary What Sora learned
- Translate Ruby into a small language, and prove the rules there.
- Write code that we do not understand as "anything can happen". Then a rule that overlooks it cannot be proved.
- Premises that allow more types get a name, and become an "if" of the theorem.
- This is still research. The switches are off by default, and they only take types back.
:::

**Sora**: So even with a proof, we still trust something. Can we trust Lean itself?

**Haru**: In [the next chat](what-proofs-rest-on.md), we look at what a proof stands on.
