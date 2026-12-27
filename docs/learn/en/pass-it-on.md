---
title: "sigfactory Case 4: An argument you only pass on"
---

::: summary In this chat
Some methods take an argument and only pass it on to another method. Then its type can be the type of the place it goes to. We show in Lean that this is not too wide and not too narrow.
:::

## 1. Pass it on

**Sora**: I tried two ways to register a customer. One passes the name straight through. The other converts it to a string first.

::: pin
```ruby
class SignUp
  def start(name)
    Customer.create!(name: name)
  end

  def polite(name)
    Customer.create!(name: name.to_s)
  end
end
```
:::

**Haru**: In the RBS of `Customer.create!`, `name` is a `String`. If you pass `7`, `sigfactory check` finds it.

**Sora**: What happens if I call `SignUp.new.start(7)` instead?

**Haru**: What does `start` do with `name`?

**Sora**: It only passes it on. So couldn't `name` be a `String` in `start` too?

**Haru**: And in `polite`?

**Sora**: That one calls `to_s` first, so `7` is fine. `String` would be too strict there.

**Haru**: So when may we say it? Let's make that a theorem.

::: unpin
:::

## 2. A model of a method

**Haru**: From the code of the method, we copy only what happens to the argument.

::: pin
```lean
inductive Body (V : Type) where
  | done                -- the end
  | stop                -- raise
  | hand (next : Body V)
      -- pass name on as it is
  | change (make : V → V)
      (next : Body V)
      -- change it, like name.to_s
  | choose (way : V → Bool)
      (yes no : Body V)
      -- an if
```
:::

**Sora**: `start` is a `hand` and then `done`. `polite` is a `change` and then `done`.

**Haru**: +👍

**Haru**: `(next : Body V)` says that the rest is one of these forms again. So it can describe a long method too. But it has no form for a loop or a `rescue`. `V` is the kind of value, and it can be anything.

**Haru**: Next, a function that asks "may we say it for this form?"

```lean
def always : Body V → Bool
  | .done => false
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .choose _ yes no =>
      always yes && always no
```

**Sora**: `done` without passing it on is `false`. Changing it first is `false`. For an `if`, both ways have to be `true`.

**Haru**: `only` means "from here on, it passes on nothing but the same value".
A way that ends in `raise` is `true`, because a call that goes there never comes back anyway.

::: unpin
:::

## 3. Exactly the same

**Haru**: This is the theorem. `T` says which values the next method takes.

::: pin
```lean
theorem same_as_the_callee
    (T : V → Prop) (body : Body V)
    (h : always body = true) (v : V)
    (ended : ends body v = true) :
    (∀ w ∈ handed body v, T w) ↔ T v
```
| You see | You read |
| --- | --- |
| `always body = true` | If every way passes the value on as it is |
| `ends body v = true` | And this `v` does not end in a `raise` |
| `∀ w ∈ handed body v, T w` | The next method takes every value it is handed |
| `↔ T v` | Exactly when it takes `v` itself |
:::

**Sora**: I know `↔` from [checking results](check-the-answer.md). "If one side holds, so does the other."

**Haru**: It matters that it goes both ways. What does right to left say?

**Sora**: "If `v` is a `String`, every value passed on is a `String`." Give `start` a good value, and the `create!` inside fits its type.

**Haru**: And left to right?

**Sora**: "If the values passed on are `String`s, `v` was a `String`." So if `v` is not a `String`, the call to `create!` always breaks the rule.

**Haru**: So refusing `start(7)` is the same as refusing `create!(name: 7)`. It is not too strict, and it misses nothing.

::: unpin
:::

## 4. What cannot be proved

**Sora**: Could `always` be less strict? Like "it is enough if one way passes it on".

**Haru**: No. And Lean can show that too. One example is enough. We call it a **counterexample**.

::: pin
```lean
-- The next method takes only true.
-- The caller passes false.
example :
    let T := fun v : Bool =>
      v = true
    let body : Body Bool :=
      .change (fun _ => true) .done
    (∀ w ∈ handed body false, T w) ∧
      ¬ T false := by
  simp [handed]
```
:::

**Sora**: It changes the value to `true` on the way, so what it passes on is fine. But the `false` that came in is not.

**Sora**: `¬` is "not", right? The left side holds, and the right side does not.

**Haru**: So with a `change`, writing `T` would refuse a call that works. `polite(7)` is one.

**Haru**: The real file also has a counterexample for "only one way of an `if` passes it on".

**Sora**: A proof says "we can go this far". A counterexample says "and no further".

**Haru**: +🎉

::: unpin
:::

## 5. The real thing

**Haru**: Let's run the real sigfactory. Before adding calls to either method, I turned on `infer_types`, the switch from [chat 8 (type inference)](your-own-code.md). It is off by default.

```
$ bundle exec sigfactory rbs
```

```rbs
def start: (::String name) -> …
def polite: (_Needs_to_s name) -> …
```

**Sora**: `start` takes a `String`. `polite` takes "something that has `to_s`".

**Haru**: I shortened the signatures above. Save `SignUp` in `app/services/sign_up.rb` without a file name comment. Add calls to `start(7)` and `polite(7)` and run `check`. Here is the finding, wrapped to fit.

```ruby
# app/services/desk.rb
class Desk
  def run
    SignUp.new.polite(7)
    SignUp.new.start(7)
  end
end
```

```
app/services/sign_up.rb:3:27: [error]
Customer.name takes String, not Integer.
```

**Sora**: That's inside `start`, on the line that calls `create!`!

**Haru**: Yes. This time the calls let sigfactory infer `Integer` for both parameters. In `polite`, `to_s` turns it into a string before it reaches `create!`.

**Haru**: The earlier type for `start` asks the caller: "please pass a `String`". It does not promise that `name` is always a `String` inside, because a value with no known type can still be passed.

**Haru**: So sigfactory does not write this type when the method also uses the argument for something else.

## 6. Where there is no proof

**Sora**: In [chat 9 (argument types)](what-it-needs.md) there was an `interface` for "it always calls `name`". Is that proved in the same way?

**Haru**: No. The idea is similar, but that rule has no proof in Lean yet. Tests check it.

::: pin
| Rule | What we have today |
| --- | --- |
| An argument that is only passed on has the type of the next place | A proof in Lean, about the model |
| The type for the `belongs_to` argument in [chat 9 (argument types)](what-it-needs.md) allows a `Customer` or `nil` | A proof in Lean of the contract at that place |
| A method that is always called becomes an `interface` | Tests |
| Reading these forms from Ruby code | Tests |
:::

**Sora**: Every rule needs the last line.

**Haru**: Yes. A Ruby program decides that `start` is "`hand`, then `done`". If it reads the code wrong, the theorem is still right, but the type is wrong.

::: unpin
:::

::: summary What Sora learned
- When a method only passes an argument on, it can have the type of the next place. The `↔` says that this is not too wide and not too narrow.
- A counterexample shows what goes wrong if we allow the method to change the value before passing it on.
- The type is a request to the caller. It is no promise about the value.
- These types come with `infer_types`, which is off by default. The `interface` rule of [chat 9 (argument types)](what-it-needs.md) has no proof yet.
:::

**Sora**: Can Lean get closer to the part that reads the Ruby code?

**Haru**: That is what [the next chat](your-code-in-lean.md) is about.
