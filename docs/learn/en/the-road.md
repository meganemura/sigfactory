---
title: "The road · Chat 14: Where it goes from here"
---

::: summary In this chat
On 26 December 2026, the [goals](https://github.com/meganemura/sigfactory/blob/main/docs/goals.md) ask three questions. Can we use the types, can we cover every place, and how much must we take on trust?
:::

## 1. Try a change

**Sora**: I'd like to rename `Order#receipt_text`. Can I replace every `receipt_text`?

**Haru**: Imagine a basket with a method of the same name. You need to know which calls reach the order, including the ones you might miss.

**Sora**: I want a tool that tells me when it cannot tell.

**Haru**: That's one test of usefulness. We want safe renames for nine out of ten names the app is free to change. We count renames that rely on an agent’s promises separately. We also want every finding from a check to point to a real problem or a missing declaration.

**Sora**: Would I find out which tests still call the old name?

**Haru**: We want to point to the lines a change breaks before you run the tests. We have not measured how well we can do that yet. To include tests in a check, set `Sigfactory.check_tests = true` in `config/sigfactory.rb`. It is off by default. Knowing the receiver class alone cannot tell us whether a test will pass.

## 2. Who writes the type?

**Sora**: Suppose I know the shop takes a gift message as text. Can sigfactory see that?

**Haru**: It can derive some types from the code and the running app. But a customer can send all sorts of things. A coding agent can read the shop's rules and write the missing type in RBS if there is evidence for it.

**Sora**: And if we don't know?

**Haru**: Leave it `untyped` and say why. A type the agent writes is a promise. Even a type derived using that promise depends on it.

## 3. What must I believe?

**Haru**: Imagine two screens sending the same message. Both rely on the same form to reject numbers. Two calls, one assumption to check.

**Sora**: What if another screen skips the form?

**Haru**: That's a line where the promise might break, a **leak**. We want to list every such line, check what we can, and leave you a short list of assumptions about the shop.

**Sora**: Do I have to read the code of every gem too?

**Haru**: The plan is to check each library fact against the source of the gem version in `Gemfile.lock` and record the lines once. We still have work to do on both lists.

**Sora**: [Show me one leak I can close.](a-promise.md)
