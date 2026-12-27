---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in one hour.
---

Reach 95% of results, parameters and instance variables, **derived plus promised**, in **60 minutes**.
Keep scope and denominator fixed. Stop at the deadline. Save each batch privately with evidence.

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
ones. Exclude broad fillers and unsupported claims. Call a number a draft until it is regenerated.

## Constraints

Before timing, prepare gems, caches and the database in a disposable copy. Leave the original untouched.
[Candidate](source-review.md) · A summary hid `&.`. While leak analysis runs, recheck
operators, branches and callers in the original source. Start with new diagnostics.
Keep repairs outside the frozen copy. Share only aggregate results.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Progress

Start by naming the stages (startup, inference, drafting, checks), what
survives a stop and the [estimated time left](../../../docs/typing-session.md#timing).
At each stage end, give one number, the next step and a revised range in
one or two lines. Refresh the estimate every two minutes. Explain slips immediately.
Share baseline coverage as soon as available. At minutes 10, 20, 40 and 60 give derived and promised
coverage, open assumptions and the five supporting the most promises. Label pending work, and say
"not analysed" for assumptions before the first leak analysis.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`.
Use the start of [background generation](../../../docs/typing-session.md#1-establish-the-baseline-once) as minute zero.
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

- When a small draft passes checks, apply this [candidate rule](first-pass.md).
  Defer leak analysis until every [slot](../../../docs/typing-session.md#inventory) has evidence or a specific blocker.
  Report drafted, skipped and untouched counts. Never mark unseen slots skipped.
- Apply batches after saving the baseline. Repeat [draft checks](../../../docs/typing-session.md#draft-checks)
  between edits. Investigate every new diagnostic and gap in evidence.
- Reserve the measured generation and check times plus leak and suite time.
  [Regenerate together](../../../docs/typing-session.md#comparison) once and
  [review leaks](../../../docs/typing-session.md#leaks) after that first pass. If time runs out, mark checks pending.
  Only run a third generation to verify that removing or repairing the failed declarations kept the rest.
  Keep the sample read inside the hour.

## Traps

- [Candidate](replacements.md) · Drafts missed replacements. Before trusting `.new`, trace test doubles,
  overrides and reflective writes to the reader. If a substitute reaches it, cover both or leave it open.
- Check dynamic calls, circular evidence and indirect losses. Compare positions and full diagnostics.
  Declaring `each` or `size` on an `Enumerable` class can untype relation calls in every model. A clean
  draft check misses it. After regeneration read `sigfactory untyped` for the cause.
- Before removing a declaration that matches one generated type, check its other positions.
  [Save the current signatures](../../../docs/typing-session.md#leaks) and run `typing-loss` after regeneration.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
- [Candidate](empty-input.md) · A draft missed nil from a collection lookup.
  For Array#first, #last or #sample without arguments, check every caller, including tests.
  Unless the array is nonempty or a guard excludes nil, follow nil through each
  forwarded argument. Cover it in the contract or leave the position open.
