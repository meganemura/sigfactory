---
title: "The road · Chat 14: Where it goes from here"
---

::: summary In this chat
What is missing on the way to the goal, and in what order do we work on it? We also talk about what is not decided yet. This is how things stood on 24 December 2026.
:::

## 1. What is missing?

**Sora**: 3 or 4 names in 10 cannot be renamed yet. Why not?

**Haru**: In all three apps, the most common reason is the same: the object that the code calls the method on is `untyped`.

**Sora**: Like `thing.label` in chat 13.

**Haru**: Another big reason used to be that sigfactory did not read views and tests.
Now it reads views from the start, and tests if you turn on a switch.

**Sora**: So what is left is types.

**Haru**: Mostly. So the main work from here is to add types.

## 2. The order

**Haru**: But there is an order.

::: pin
- **First, close the holes.** Fix the places where sigfactory writes a wrong type.
- **Then work on three things side by side.**
  - More types for your own code
  - More contracts for Rails and other gems
  - Fewer causes of false findings
:::

**Sora**: Why do the holes come first?

**Haru**: Remember "know one, know the next" from chat 8.
What if the first one is wrong?

**Sora**: Then the next one is wrong, and the one after that.

**Haru**: Exactly. For the other three, the first two goals decide. We take what makes many more names safe to rename, or removes many false findings.

**Sora**: Where will the new types come from, for example?

**Haru**: From variables that a controller sets and a view reads.

```ruby
# app/controllers/stories_controller.rb
def show
  @story = find_story
end
```

```erb
<%# app/views/stories/show.html.erb %>
<h1><%= @story.title %></h1>
```

**Haru**: Once the type of `@story` is known, every call on `@story` in the view can be checked.
After that come the values passed to partials, and the arguments and return values of methods.

**Haru**: For arguments, sigfactory now collects the calls and takes the class from them, as in chat 9.
Where it cannot find every call, we are trying the `interface`. It finds wrong calls. But it does not say the class, so it gives us no more names to rename.

**Sora**: And the false findings?

**Haru**: In the table of chat 13, few of them were in test files. The day before, there were more there than in the app.
Test tools like Capybara add methods while the tests run, and we taught sigfactory about them one by one. We fix the causes in the app the same way.

::: unpin
:::

## 3. Some days there are fewer types

**Sora**: So there are more types every day.

**Haru**: Some days there are fewer types. Let me tell you about `params[:id]`.

**Haru**: When you open `/goods/42`, `params[:id]` is `"42"`. What is its type?

**Sora**: `String`!

**Haru**: sigfactory wrote that too. It had a rule: "if nobody writes over it on the way".

**Haru**: Then we found that code like this can exist.

```ruby
# config/routes.rb
constraints(->(req) {
  req.path_parameters[:id] = 1
}) do
  resources :goods, only: :show
end
```

**Sora**: The routes put the number `1` into `params[:id]`! That is not a `String`.

**Haru**: People do not usually write that, but they can. Each time we found a way, we added to the rule.
After six rounds, we still found seven more ways. This is one of them.

**Sora**: That could go on forever.

**Haru**: So we gave this type up. It is `untyped` now. We kept [a record of it](https://github.com/meganemura/sigfactory/blob/main/docs/research/2026-12/22-route-keys-withdrawn.md).

**Sora**: But you had it already.

**Haru**: The seven ways are now in the collection of failures from chat 8. If we find a better rule, it has to pass all seven before the type comes back.

::: big accent
Being right
comes first
:::

## 4. Before the switch goes on

**Sora**: When will `infer_types`, the types for my own code, be on by default?

**Haru**: Two things have to be done first.

1. We look for wrong types, and find no more.
2. Turning it on no longer adds false findings.

**Haru**: For the second one, the code alone cannot always decide.

```ruby
def account = Account.first
def title = account.name
```

**Haru**: With the switch off, `account` is `untyped`, and you get a notice that `name` could not be checked.
With it on, the notice becomes a finding: `account` may be `nil`.

**Sora**: If there is no account, `first` gives `nil`, and it fails.
But we always create an account first...

**Haru**: And "we always create an account first" is not written anywhere in the code.

**Sora**: It is about the data. Only a person knows that.

**Haru**: So the goal is not that a person writes nothing. It is that a person writes almost nothing.
`sigfactory untyped --lines` gives a rough guide to where one line may help most.

## 5. Proofs, one step at a time

**Sora**: What is next for Lean?

**Haru**: In the table of chat 12, the proofs for your own code were "only begun". That is where the work is now.
For each way to write something in Ruby, we make a theorem: "code of this shape may get this type".

**Sora**: So the "checked to be safe" of chat 8 will come to mean "proved".

**Haru**: +👍

**Haru**: There is no proof yet that connects everything, from reading the app to the RBS. That is still far away.

## 6. What we do not know

**Sora**: When will it reach 90%?

**Haru**: There is no date. We cannot say yet how long it will take.

**Haru**: And types may not solve everything. Some names cannot be renamed for other reasons. For example, the code may write a name as a symbol, as in `send(:total)`.

::: big accent
Say when
we do not know
:::

**Sora**: It is the same idea here too.

**Sora**: Is it only for Rails until then?

**Haru**: When 80% of the names in all three apps can be renamed, just before the goal, we start serious work on Ruby code without Rails.
You can use it on the code of a gem today, but it knows only a few of the types there.

**Sora**: Can I help?

**Haru**: Run `sigfactory check` on your app. If you see a strange finding, [please tell us](https://github.com/meganemura/sigfactory/issues/new/choose).
It is not at 1.0 yet, so it can be wrong.

**Haru**: The mistake that you find goes into the collection of failures, and closes the next hole.

**Sora**: :ok:

::: summary What Sora learned
- The names that cannot be renamed mostly wait for types. Holes are closed first, and then more types come.
- A type that may be wrong is given up, even when that means fewer types.
- Nobody knows yet when it will reach the goal.
:::

**Haru**: Thank you for reading to the end. If you want more of RBS, go on to the [extra chats on RBS](bot-and-top.md). To look inside the proofs, there are the [extra chats on Lean](prove-a-contract.md).

**Haru**: :thanks:

**Sora**: :thanks:

::: note
Read more: [README](https://github.com/meganemura/sigfactory/blob/main/README.md) · [Type rules](https://github.com/meganemura/sigfactory/blob/main/docs/rules/README.md) · [Goals](https://github.com/meganemura/sigfactory/blob/main/docs/goals.md) · [Research journal](https://github.com/meganemura/sigfactory/blob/main/docs/research/README.md) · [How each number is measured](https://github.com/meganemura/sigfactory/blob/main/docs/metrics.md)
:::
