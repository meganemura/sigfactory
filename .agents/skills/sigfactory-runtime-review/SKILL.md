---
name: sigfactory-runtime-review
description: Check, after a high-risk change has merged, that the types sigfactory now writes for a Rails app hold while the app's own test suite runs, with sigtap, and close the change's runtime review. Use to work through the queue `runtime` of bin/queue, or before handing on a change that types method results or instance variables in booted apps.
---

# Check a merged change's types at run time

Work from the sigfactory root. Read [the repository instructions](../../../AGENTS.md). [sigtap](https://github.com/meganemura/sigtap)'s README has its options and its report form.

## What counts

sigtap runs a command with a TracePoint on every method a signature declares, and records each call whose arguments, result, or yielded values the signature does not hold. A review compares two runs of the same app and the same suite: the signatures sigfactory writes before the change (its parent on `main`) and after it (the merge commit). The verdict is the rows the second run has and the first does not.

| Row in `sigtap diff BASE NEW` | Meaning |
|---|---|
| new finding | the change wrote a type that a real call breaks: a hole the change made |
| gone finding | the change made a type `untyped` or exact where it was wrong before |
| `refuted: H_...` (with `--ivars`) | library code wrote a typed instance variable on an app object, which the hypothesis named says never happens |
| `modeled: ...` | such a write that sigfactory models; not a finding |

A finding that the base run also has is not the change's: rows of Ruby's own signatures (core RBS) appear on both sides and cancel. A review passes with 0 new findings and 0 new `refuted:` lines on every app.

## 0. Take the next change, and keep going

~~~sh
ruby bin/queue runtime next --claim --as NAME   # exits 3 when nothing is free
~~~

Then run steps 1 to 4 on that change. The hold lasts a day; claim it again to extend it. After `done`, `list` can still show the closed issue, and `next --claim` can take it again: read the issue, and if it is closed, claim the next free one. When every app passes:

~~~sh
ruby bin/queue runtime done NUMBER --as NAME --note "sigtap 0 new on each app (BASE8 -> HEAD8)."
~~~

When an app shows a new finding, read it first (step 4). A real one goes to the change's author to fix forward on `main`; hand the item back with `ruby bin/queue runtime release NUMBER --as NAME --note "..."`, naming the method, the call site, and the shape that broke it, and leave the review open until the fix merges. Then take the next change.

## 1. Pick the two commits

The head is the change's merge commit on `main`; the base is its first parent. GitHub's `base.sha` on the pull request can be older than that parent. When several reviewed changes merged in a row, one run on the last merge against the parent of the first covers them all, and each item's note names that range.

Skip the run when `git diff --stat BASE HEAD -- lib` is empty: the signatures cannot differ, so the review passes with that note.

## 2. Write the signatures on both sides

For each app, in a copy of it per side, never in the app itself (`bin/worktree REF DIR` gives each ref its own checkout):

~~~sh
bundle exec ruby -I<checkout>/lib <checkout>/exe/sigfactory rbs
~~~

with `Sigfactory.types_from_bodies = true` in the copy's `config/sigfactory.rb`. Turn on a switch the change adds when its new types appear only with that switch on, on both copies. Leave a switch the merge turns on by default unset, so each side uses its own default. Boot the copy in the test environment, so a Postgres app uses the test database the suite uses. On a reused copy, delete `.sigfactory/facts.json` before the write: the copy can keep facts from an earlier checkout, and `sigfactory rbs` then writes signatures from those facts. After the write, the facts file's mtime must be from this boot; a short log with no `wrote` lines is not proof that the app booted. Keep `.sigfactory/results.json` of each side: `bin/typediff BASE_RESULTS NEW_RESULTS` lists the slots the change gained, lost, or changed, which tells you where to look in step 4 and whether to add `--ivars`. Also compare the files under `sig/sigfactory/`. A change can rewrite a signature that Signatures writes from the model, such as `dup`, while `results.json` stays the same. `bin/typediff` then lists no names, and `--only` would watch nothing. A unified diff can also show a method moved with the same type: compare the lines as a set before you call the types changed.

## 3. Run the suite under sigtap

~~~sh
bundle exec ruby -I<sigtap>/lib <sigtap>/exe/sigtap run --dir tap-SIDE -- bundle exec rspec   # or bin/rails test
bundle exec ruby -I<sigtap>/lib <sigtap>/exe/sigtap diff tap-BASE tap-NEW
~~~

- Add `--ivars` on `run` for both sides when the change types instance variables. `sigtap diff` takes no `--ivars`. The flag costs about ten times the run time, so a run on one side only is not a comparison.
- Run the base once per commit and keep its folder: every later review against that base reuses it.
- `--only NAMES` with the methods `bin/typediff --names` gave narrows the new side when the suite is slow. A narrowed run has no meaningful gone rows; count only new ones.
- `run --dir` exits 2 when the folder already holds `plan.json`. Delete an incomplete folder before a rerun.

## 4. Read each new row before you call it a hole

1. Open the method's source and the call site the row names. Check the value's class against the written type, with `nil` and subclasses.
   A row `expected Model & Model::_Unsaved, given Model` can be a record whose row is not written, while `_Unsaved` lists a method RBS::Test will not accept: a private method (`initialize_copy`, or a private method of the app written `(*untyped, **untyped)`), or `(*untyped)` against a method that takes no rest (`dup`, `tap`). Read the interface and the record's public methods before you call the value saved. A leftover `_Unsaved` row on both sides is not new.
2. A row whose method the change did not touch (not in the typediff and not in the signature diff) is noise from test order or sampling: run that test file again on both sides before you report it.
3. A real hole goes into `test/probes/` as a case too (the [soundness hunt](../sigfactory-soundness-hunt/SKILL.md) has the form), so CI keeps it from coming back.

## Traps

- The app's Steepfile is the app's own. sigtap reads the one it finds in the copy: keep the Steepfile that names `sig/sigfactory/` and the app's own `sig/`, and put it back if another tool replaced it.
- A suite that needs a database needs the server running in the container, and its own database names per copy, so two copies never share one.
- A `DATABASE_URL` left from a Postgres app makes a SQLite app load the postgresql adapter and crash. Unset it before the next app.
- Write signatures with `RAILS_ENV=test`. Without it a Postgres copy looks for the development database, and `sigfactory rbs` stops when that database is missing.
- After you point a reused copy at a new checkout, install its bundle and write the signatures again. Files left from the last review are not this comparison. Delete `.sigfactory/facts.json` before the write: a reused copy can keep facts from an earlier checkout even when `sigfactory rbs` rewrites `sig/sigfactory/`. Check the facts mtime after the write.
- `--ivars` can slow a suite enough that a test which asserts a wall-clock limit fails. Rerun the suite. A failed suite is not a comparison.
- A boot that watches files can hang after it writes the facts, waiting for the watch children to exit. The test environment completed where the development boot hung.
- Campfire's suite needs `ffmpeg` and `ffprobe` on `PATH`. Without them the video tests error, and a failed suite is not a comparison.
- Writebook runs on Ruby 3.4. A shell that stays on Ruby 4.0 rewrites its lock.
- A mise shim for `bun` with no version made a browser suite miss its login page. Put a real bun install on `PATH`.
- A suite log can bury the findings line under deprecation warnings. Read the last lines of the log.
- `RAILS_ENV=test` left from an app suite makes the shop fixture load a test database it does not have. Unset it before `bin/probe`.
- A container that was reclaimed keeps `/tmp` but loses its processes: restart the database server, and run a long suite in the foreground in parts, since a background job dies with the turn.
- A literal with invalid UTF-8 bytes in the app's code once crashed `sigfactory rbs` on one side. A side that errors is not a pass: report the crash with its backtrace as a main-breaking fix.
- `bin/queue` changes with `main`: an old checkout once read review labels after the queue had moved to issues, and listed nothing while two reviews waited. Run it from a checkout of the current `main`.
- A high-risk change can merge without its review issue, as when it merged before the workflow that opens them. The guard on `main` after each merge still covers it: name the merge in that run's note, so its review is on record.
- A run that finds no free space stops partway through a copy. Check `df` before a long run, and remove old copies of earlier runs, not the base this run reuses.
