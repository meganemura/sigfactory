---
title: "Try it · Chat 2: Run it on your app"
---

::: summary In this chat
Sora adds sigfactory to a Rails app, reads the first result, and runs it in CI.
:::

## 1. Install

**Sora**: Where do I start?

**Haru**: Add it to the development group of your `Gemfile`, and run two lines.

```ruby
group :development do
  gem "sigfactory", require: false
end
```

```sh
bundle install
bundle exec sigfactory init
```

**Haru**: You need Ruby 3.4 or later. It starts your app on the way. Your database can stay off, as long as your app has a `db/schema.rb` or a `db/structure.sql` and uses SQLite or PostgreSQL.

**Sora**: It starts my app? I thought this was static analysis, which only reads code.

**Haru**: The check of your code is static. It only reads.
sigfactory starts the app before that, to prepare.

**Haru**: A Rails model gets methods like `email` from the database table, after the app starts.
They are not written anywhere in your code.

**Haru**: So sigfactory asks the running app which models and columns it has, and writes the answers to a file. [Chat 4](04-the-running-app.md) says more.

**Sora**: It works! It printed a lot.

```
wrote Steepfile
wrote config/sigfactory.rb
wrote .sigfactory/facts.json (8 models)
wrote 573 files in sig/sigfactory
wrote .sigfactory/baseline.json
```

**Haru**: This is what the sample shop app prints too. It took about 10 seconds.

**Sora**: 573 files! Do I have to read them?

**Haru**: No. sigfactory writes those files and keeps them up to date. You never edit them.

## 2. The first result

**Sora**: Then it said this.

```
Order has no column staus.
Did you mean status?
1 diagnostic (65 in the baseline)
```

**Sora**: I will fix the typo. But what is "65 in the baseline"?

**Haru**: When you add a check to an app that already exists, it often finds many things on the first day.
What if you had to fix all of them before you could use it?

**Sora**: I would give up.

**Haru**: So the things that were there before go on a shelf, called the **baseline**.
From then on, you see only what is new.

::: big
Stop the mistakes
from today on
:::

**Sora**: Does my typo go on the shelf too?

**Haru**: No. A wrong column or association never goes there. You see it every time until you fix it.

**Haru**: The shelf holds what Steep says in its own words, and the calls it could not check.

## 3. Every day

**Sora**: I changed it to `status`.

```
$ bundle exec sigfactory check
0 diagnostics (63 in the baseline)
```

**Haru**: +🎉

**Sora**: 65 became 63.

**Haru**: The typo also kept the code after it from being checked. Your fix solved that too.
When that happens, `sigfactory baseline` tidies the shelf.

::: pin
| When | Command |
| --- | --- |
| You wrote some code | `sigfactory check` |
| You fixed something from before | `sigfactory baseline` |
| In CI | `sigfactory check --frozen` |
:::

**Sora**: Do I have to make the RBS again before `check`?

**Haru**: `check` does it. If you add a column, the next `check` notices and asks the app again.

## 4. In CI

**Sora**: What is different about `--frozen`?

**Haru**: It does not start the app. It reads only the files that you committed, so it needs no database.

**Sora**: What if I forget to update those files?

**Haru**: It tells you that they are old, and stops.

```
$ bundle exec sigfactory check --frozen
sigfactory: db/schema.rb changed since
.sigfactory/facts.json was written;
run sigfactory rbs
```

**Haru**: So commit `Steepfile`, `config/sigfactory.rb`, `.sigfactory/`, and `sig/sigfactory/`.

**Sora**: :ok:

::: unpin
:::

::: summary What Sora learned
- `init` does everything from the settings to the first check.
- What was there before goes on a shelf, the baseline. You see only new mistakes.
- A wrong column or association never goes on the shelf.
- CI runs `check --frozen`, with no app and no database.
:::

**Sora**: I wrote a new class, and it says it cannot check it.

**Haru**: Let's fix that in [the next chat](03-unknowns.md).
