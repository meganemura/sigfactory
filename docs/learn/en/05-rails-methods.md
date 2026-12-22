---
title: "How it works · Chat 5: Who vouches for a Rails method?"
---

::: summary In this chat
The database tells us the types of the columns. For the methods of Rails and other gems, a "contract" vouches for the type, after a check of the code inside the method.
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
| A contract holds | Meaning |
| --- | --- |
| Premises | Which methods it relies on, and what is in them |
| Types | What to write in the RBS |
| A model | Only the rule itself, written in Lean |
| A check against the real thing | Run the real Rails, and compare it with the model |
| A test that must fail | Break a premise, and see that the check stops |
:::

**Sora**: A contract between what and what?

**Haru**: It says: "If these premises hold, you may write this type."

**Sora**: And if they do not hold?

**Haru**: Then sigfactory does not write the type. It goes back to `untyped`.

::: unpin
:::

## 3. Look inside the method, not at the version

**Sora**: So a contract says something like "good for Rails 8.1"?

**Haru**: It does not look at the number. It looks **inside** the method.

**Haru**: sigfactory makes a short value from the body of the method, like a fingerprint.
A new space or a new comment does not change it. A change in what the code does changes it.

**Sora**: So if a new Rails comes out, and the body is the same?

**Haru**: The contract still works. If the body changed, the type stays away until someone checks it again.

```mermaid
flowchart TB
  A["The method body<br>in your app's gems"] --> B{"Same fingerprint as<br>the checked body?"}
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

**Sora**: That is mean.

**Haru**: The type goes away and becomes `untyped`. `sigfactory untyped` gives the reason.

```
sigfactory types it only while
ActionController::StrongParameters#params of actionpack
is the method it checked, and here defined again in
config/initializers/params.rb, so it stays untyped
```

**Sora**: It vouches only for the method it checked. This is another method now, so it gives no type.

**Haru**: +👍

**Haru**: It would rather take a type back than leave a wrong one. It is the same promise again.

::: summary What Sora learned
- Contracts give the types of Rails methods.
- A contract is tied to what is inside a method, not to a version number.
- If the body is different, or the app replaced the method, there is no type.
:::

**Sora**: So we have the database and Rails. The rest is the code I wrote.

**Haru**: That is [the next chat](06-your-own-code.md).
