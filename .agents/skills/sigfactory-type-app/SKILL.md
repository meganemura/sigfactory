---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in 30 minutes.
---

Reach 85% of results, parameters and instance variables, **derived plus promised**, in **30 minutes**,
with types a reader can trust. Keep scope and denominator fixed. Stop at the deadline. Save each batch
privately with evidence.

## The 30 minutes

The baseline and one regeneration take most of the time, so run nothing else that long.

| By minute | Done |
| --- | --- |
| 0 | Start [background generation](../../../docs/typing-session.md#1-establish-the-baseline-once) with `rbs --preview`. Skip the suite and `assumed` for now. |
| 0 to the baseline's end | Read shared methods and trace callers to producers. If the log announces a preview directory, use `typing-list --preview DIR` to focus source review. Write notes only. |
| baseline + 5 | Save a copy of `sig/sigfactory`. Write one batch for untyped slots only, from `typing-list`; run `check-hand` and `typing-loss --draft`. |
| 30 minus one regeneration and 3 | Reread each draft's source for nil, `&.`, operators, test stubs and `db/` or script callers. Start the one regeneration. |
| 30 | Remove what `after.check` or `typing-loss` rejects and report. |

The preview is provisional. Never load it in a checker or cite it as evidence. Wait for success and
run `typing-list` without `--preview` before writing signatures or counting positions.

A declaration replaces the method's whole signature, so drafts written before `typing-list` redeclare typed
places. On a slow app a baseline and a regeneration take 20 of the 30 minutes: there is room for one batch,
so write the one that types the most places.

The generated files leave out what you declare by hand. To check a removal with `check-hand` after the
regeneration, put the saved `sig/sigfactory` back first, or it reports methods as missing.

After a removal, report the count as the regenerated number minus the removed positions, and say that it
was not regenerated again. Report leaks and assumptions as "not analysed" and the sample as unread.
Run them after the 30 minutes if the person wants them.

## Count

Show the two kinds apart ([why they differ](../../../docs/goals.md#derived-types-and-promised-types)).

- **Derived**: typed positions in the baseline. Promises never change this number.
- **Promised**: positions untyped in the baseline that now hold your handwritten type. Keep a declaration
  when you can name the lines that make it true and regeneration shows no lost type and no new diagnostic.
- [Candidate](counting.md) · Judge each declaration on its own. Drop the one that fails and keep the rest.
  A leak leaves a promise open, not rejected. Correct or remove one that is known to break.

Beside them report types regeneration added because of a promise, open leaks with their assumptions, and
[wrong types found in a sample](../../../docs/typing-session.md#sample-the-promises) read by a fresh agent.
A clean draft check does not show that a type is right. Require no new test failures and report existing
ones. After the regeneration, run the suite once under [sigtap](https://rubygems.org/gems/sigtap) where
you may run it: `bundle exec ruby -I<sigtap>/lib <sigtap>/exe/sigtap run -- bin/rails test`. It costs
about one run of the suite and names the declarations that a real value breaks, with the caller. Exclude broad fillers and unsupported claims. Call a number a draft until it is regenerated.

## Constraints

Before timing, prepare gems, caches and the database in a disposable copy. Leave the original untouched.
In the disposable copy run `bundle exec sigfactory allow` once: each copy is a folder of its own. The person must have
said that the app may run; never allow one that they did not name.
[Candidate](source-review.md) · A summary hid `&.`. While leak analysis runs, recheck
operators, branches and callers in the original source. Start with new diagnostics.
Keep repairs outside the frozen copy. Read source and callers directly in the authorized private workspace.
Keep source, paths and declarations there. Share only totals and percentages outside it.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Progress

Start by naming the stages (startup, inference, drafting, checks), what
survives a stop and the [estimated time left](../../../docs/typing-session.md#timing).
At each stage end, give one number, the next step and a revised range in
one or two lines. Explain slips immediately.
Share baseline coverage as soon as available. At minutes 10, 20 and 30 give derived and promised
coverage. Label pending work.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`. Before the baseline, also check
every folder of code the app loads, such as `engines/*/app`, and set `Sigfactory.check_tests = true`.
A draft that a test, a `db/` script or another caller contradicts, with nil or another class, is then a
diagnostic in `check-hand`. A stub or a double does not show there.
Use the start of [background generation](../../../docs/typing-session.md#1-establish-the-baseline-once) as minute zero.
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

- Cover the places that many others read first, and one [slot](../../../docs/typing-session.md#inventory)
  family at a time. Report drafted, skipped and untouched counts. Never mark unseen slots skipped.
- Apply batches after saving the baseline. Repeat [draft checks](../../../docs/typing-session.md#draft-checks)
  between edits. Review every evidence gap. Set aside the declaration behind any new diagnostic
  before regenerating, even on a seemingly unreachable path. For each `At risk` warning, trace
  the generated type to a draft. Set aside only a draft that removes its support. Record uncertain
  links and compare those positions after regeneration, even if draft losses were zero.
- A draft check misses some errors that regeneration shows. Before the regeneration, check that each
  class your drafts name is one that sigfactory or a library declares: a name copied from generated
  signatures may not resolve.

## Traps

- When adapting a generated signature, omit the overload containing `::Sigfactory::for_the_body_alone`.
  It lets the checker read the body. Its alias can disappear on regeneration. Check the body with
  the remaining signature and leave the declaration open if it fails.

- [Candidate](replacements.md) · Drafts missed replacements. Before trusting `.new`, trace test doubles,
  overrides and reflective writes to the reader. If a substitute reaches it, cover both or leave it open.
  Search tests for each drafted method name, including definitions on individual objects such as
  `def @cart.items` in Shop. Trace calls on that object while the replacement is active.
- Check dynamic calls, circular evidence and indirect losses. Compare positions and full diagnostics.
  A clean draft check misses an indirect loss. After regeneration read `sigfactory untyped` for the cause.
  If `initialize(cart)` sets `@cart = cart` and loses `_Needs_price` on `cart`, look for a draft
  on a method that calls `@cart.price`, such as Shop’s `Checkout#total`. Withdraw just that draft
  and regenerate to see whether the interface returns.
- A test is a caller. If a test passes nil or a bad value to see the code raise, or stubs or redefines the
  method to return something else, the type covers it or the position stays open.
- An instance variable that a view or partial reads in an action that never wrote it is nil there.
- Write `private def` for a method the app defines as private or protected. A plain `def` is refused as a
  false signature, `check-hand` does not say so, and RBS has no `protected`.
- A nilable parameter can make an instance variable nilable after regeneration. Follow the parameter
  through assignments to readers in the method, other actions and templates. For either a parameter
  or a variable, leave the type open if any reader calls a method on the value without guarding nil.
- Before removing a declaration that matches one generated type, check its other positions.
  [Save the current signatures](../../../docs/typing-session.md#leaks) and run `typing-loss` after regeneration.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
- [Candidate](empty-input.md) · A draft missed nil from a collection lookup.
  For Array#first, #last or #sample without arguments, check every caller, including tests.
  Unless the array is nonempty or a guard excludes nil, follow nil through each
  forwarded argument. Cover it in the contract or leave the position open.
