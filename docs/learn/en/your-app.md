---
title: "Try it · Chat 4: Run it on your app"
---

::: summary In this chat
Sora adds sigfactory to a Rails app, reads the first result, and runs it in CI.
:::

## 1. Install

**Sora**: When I review an agent’s changes to my app, I want to catch calls on values that might be `nil`. Where do I start?

**Haru**: Add it to the development group of your `Gemfile`, and run two commands.

```ruby
group :development do
  gem "sigfactory", require: false
end
```

```sh
bundle install
bundle exec sigfactory init
```

**Haru**: You need Ruby 4.0 or later. sigfactory is not at 1.0 yet, so try it on your own machine first.

**Sora**: Will I see the same results as in this chat?

**Haru**: Not with 0.3.0, the version that is released now. These chats are checked with the version on GitHub that we are working on.
To try that one, change the `gem` line to this:

```ruby
gem "sigfactory",
  github: "meganemura/sigfactory",
  require: false
```

**Sora**: `init` stopped and asks me `[y/N]`.

**Haru**: `init` starts your app once, and starting an app runs its code on your computer. sigfactory does that only in a folder you have allowed. It’s your own app, so answer `y`. It won’t ask again in this folder.

**Sora**: It starts my app? I thought it only reads code.

**Haru**: To check your code, sigfactory only reads it. That is why people call it static analysis.
sigfactory starts the app before that, to prepare.

**Haru**: A Rails model gets methods like `email` after the app starts.
They are not written anywhere in the code of the model.

**Haru**: So sigfactory asks the running app which models and methods it has, and writes the answers to a file. [Chat 6 (the running app)](the-running-app.md) says more.

**Haru**: If your app uses Rails 8.1 or later with SQLite or PostgreSQL, your database can usually stay off. sigfactory reads the tables from `db/schema.rb` or `db/structure.sql`.

**Haru**: Keep the database running if those files do not settle every table (a database view, for example), if your Rails is older, or if you use another database such as MySQL.

**Sora**: It works! It printed a lot.

```
wrote Steepfile
wrote config/sigfactory.rb
wrote .sigfactory/facts.json (8 models)
wrote 640 files in sig/sigfactory
wrote .sigfactory/baseline.json
```

**Haru**: These are excerpts from the sample shop app on Ruby 4.1, the version used for development. The file count can change with the Ruby version and the gems in the bundle.

**Sora**: 640 files! Do I have to read them?

**Haru**: No. sigfactory writes those files and keeps them up to date. You never edit them.

**Sora**: What if I already use Steep? Do I have to start over?

**Haru**: No. Your `Steepfile`, the RBS you wrote, and your RBS collection stay as they are. sigfactory writes only what they do not have.

**Haru**: It writes ordinary RBS, so `steep check` can read it too. `sigfactory check` runs a type checker inside, and says the result in the words of your models.

## 2. The first result

**Sora**: After `init` I added `Receipt` from [chat 1 (the missing order)](the-typo.md) and ran `bundle exec sigfactory check`. Here’s the finding and the count.

```
Not confirmed (1): …
app/services/receipt.rb:4:24: [error]
Type `(::Order | nil)` does not have method `total`
0 diagnostics, 1 not confirmed (31 in the baseline)
```

**Sora**: One finding about `total`, and it says “not confirmed”. Why?

**Haru**: The type says that the order can be `nil`. Whether one of your customers really has no order, the code doesn’t show. sigfactory lists such findings apart, and they don’t make the command fail. A misspelled column does.

**Sora**: So I decide. We do have customers with no orders. And what does “31 in the baseline” mean?

**Haru**: When you add a check to an app that already exists, it often finds many things on the first day.
What if you had to fix all of them before you could use it?

**Sora**: I would give up.

**Haru**: So the findings about the code you already have go into a list, called the **baseline**.
From then on, you see only what is new.

**Sora**: What if `last_order.total` had been there from the start?

**Haru**: A call on a possible `nil` can go into the baseline. We added ours later, so it showed up as new. Wrong column or association names stay out of the baseline.

## 3. The everyday routine

**Sora**: I want `nil` for the amount when there’s no order, so I changed the call to `customer.last_order&.total`.

```
$ bundle exec sigfactory check
0 diagnostics (31 in the baseline)
```

**Sora**: The new finding is gone. The same 31 are still in the baseline.

**Haru**: Yes. Once you fix an old finding too, update the list with `sigfactory baseline`.

::: pin
| When | Command |
| --- | --- |
| You wrote some code | `sigfactory check` |
| You solved something from the baseline | `sigfactory baseline` |
| In CI | `sigfactory check --frozen` |
:::

**Sora**: Do I have to make the RBS again before `check`?

**Haru**: `check` does it. If you add a column, the next `check` notices and asks the app again.

## 4. In CI

**Haru**: CI is the service that runs your tests and checks each time you push, on GitHub for example.

**Sora**: What does `--frozen` change?

**Haru**: It never changes the RBS. It asks the app, as `check` does, and compares the RBS that you committed with what the app gives now.

**Sora**: Who answers `y` in CI?

**Haru**: Nobody can, so you set `SIGFACTORY_ALLOW_BOOT=1` for that job. CI runs your app’s tests anyway.

**Sora**: What if I forget to commit the new RBS?

**Haru**: It names a file that is old, and stops. I left out the environment and wrapped the line.

```
$ bundle exec sigfactory check --frozen
sigfactory: sig/sigfactory/order.rbs is not
what sigfactory rbs writes here
…
run sigfactory rbs and commit sig/sigfactory/
```

**Haru**: So commit `Steepfile`, `config/sigfactory.rb`, `.sigfactory/`, and `sig/sigfactory/`.

**Sora**: All 640 files?

**Haru**: Yes. Then you can read the types without starting the app, and a diff shows how they change.
The answers from the app, `facts.json`, stay out of git. sigfactory makes them again when they are missing.

**Sora**: :ok:

::: unpin
:::

::: summary What Sora learned
- `init` does everything from the settings to the first check.
- Findings about old code go into the baseline. You see only new mistakes.
- A wrong column or association never goes into the baseline.
- CI runs `check --frozen`. It stops when the committed RBS is old.
:::

**Sora**: I wrote a new class, and it says it cannot check it.

**Haru**: Let's fix that in [the next chat](unknowns.md).
