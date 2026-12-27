---
title: "How it works · Chat 7: The types of Rails methods"
---

::: summary In this chat
The database gives the types of the columns. For the methods of Rails and other gems, a "contract" gives the type, after a check of the code inside the method.
:::

## 1. The app cannot answer this

**Sora**: What does `params` return in a controller?

**Haru**: An `ActionController::Parameters` object.
But a Ruby method does not say its return type anywhere.

**Sora**: Somebody must have written a manual for Rails.

**Haru**: There is a shared collection of RBS files. It is useful, but sigfactory does not use it as evidence.

**Haru**: The collection alone does not show that it matches the Rails in your app.
Your app may also have replaced a method with its own.

## 2. Contracts

**Haru**: So sigfactory comes with **contracts**.

::: pin
| A contract has | Example |
| --- | --- |
| Premises | The code of `params` is the code that was checked |
| Types | `params` returns `ActionController::Parameters` |
:::

**Sora**: What does a contract promise?

**Haru**: "If these premises are true, you may write this type."
Each contract in sigfactory was checked against the code of Rails, by reading it and by running it. [Chat 12 (what is proved)](what-is-proved.md) shows how.

**Sora**: And if a premise is not true?

**Haru**: Then sigfactory does not write the type. It goes back to `untyped`.

::: unpin
:::

## 3. Look inside the method, not at the version

**Sora**: So a contract says something like "good for Rails 8.1"?

**Haru**: It does not look at the number. It looks **inside** the method.

**Haru**: sigfactory makes a short value from the code of the method, like a fingerprint.
A new space or a new comment does not change it. A change in what the code does changes it.

**Sora**: So if a new Rails comes out, and the code of the method is the same?

**Haru**: The contract still works. If the code changed, the type stays away until someone checks it again.

```mermaid
flowchart TB
  A["The code of the method<br>in your app's gems"] --> B{"Same fingerprint as<br>the checked code?"}
  B -->|"yes"| C{"Did the app<br>replace it?"}
  B -->|"no"| E["untyped, with the reason"]
  C -->|"no"| D["Write the type"]
  C -->|"yes"| E
```

## 4. Break it on purpose

**Sora**: I want to see it stop.

**Haru**: Let's try. When nobody touches it, `params` looks like this.

```rbs
def params: () -> ::ActionController::Parameters
```

**Haru**: Now define `params` again in a file of the app.

```ruby
# config/initializers/params.rb
module ActionController::StrongParameters
  def params = { "note" => "gift" }
end
```

**Sora**: That is a nasty trick.

**Haru**: The type goes away and becomes `untyped`. Here is the reason from `sigfactory untyped`, with the method label omitted and the line wrapped.

```
sigfactory types it only while
ActionController::StrongParameters#params of actionpack
is the method it checked, and here defined again in
config/initializers/params.rb, so it stays untyped
```

**Sora**: It gives a type only to the method that it checked. Here the method is defined again, so it gives none.

**Haru**: +👍

**Haru**: sigfactory would rather take a type back than keep a wrong one. It is the same promise again.

**Sora**: Does it find every way to replace a method?

**Haru**: No. Rails holds some values of its own, such as `Rails.application`. If code replaces one of them in a hidden way, sigfactory cannot see it.

**Haru**: There it assumes that nobody does that, and writes the type.
Other contracts have assumptions that are not checked too. `sigfactory assumed` shows which type relies on which assumption.

::: summary What Sora learned
- Contracts give the types of Rails methods.
- A contract is tied to the code inside a method, not to a version number.
- If the code is different, or sigfactory sees that it was replaced, there is no type.
- Some assumptions are not checked. sigfactory does not hide them. It lists them.
:::

**Sora**: So we have the database and Rails. The rest is the code I wrote.

**Haru**: That is [the next chat](your-own-code.md).
