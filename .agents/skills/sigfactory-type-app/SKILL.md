---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in one hour.
---

Reach 95% of results, parameters and instance variables in **60 minutes**.
Keep the original denominator. Stop at the deadline even if checks are unfinished.
Save signatures and evidence privately after each batch so the user can stop early.

At 20, 40 and 60 minutes record the latest confirmed count and percentage.
Keep draft estimates separate and mark incomplete measurements pending.
Require unchanged scope, no lost types, no new diagnostics or test failures,
and reviewed assumptions on the exact revision. Report existing failures.
Never count broad fillers, unsupported claims or unverified gains.

## Constraints

Before timing, prepare gems, caches and the database in a disposable copy. Leave the original untouched.
[Candidate](source-review.md) · A summary hid `&.`. Check operators and branches in the
original source inside the isolated copy. Share only aggregate results.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Progress

Start by naming the stages (startup, inference, drafting, checks), what
survives a stop and the [estimated time left](../../../docs/typing-session.md#timing).
At each stage end, give one number, the next step and a revised range in
one or two lines. Refresh the estimate every two minutes. Explain slips immediately.
Share baseline coverage as soon as available. By minute ten report derived
and promised coverage separately, the number of open assumptions and the
five supporting the most promises. Label drafts provisional and unknowns pending.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`.
Use the start of [background generation](../../../docs/typing-session.md#1-establish-the-baseline-once) as minute zero.
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

- When a small draft passes checks, apply this [candidate rule](first-pass.md).
  Trial 4 started two leak runs with 86 slots still untouched.
  Defer leak analysis until every [slot](../../../docs/typing-session.md#inventory) has evidence or a specific blocker.
  Report drafted, skipped and untouched counts. Never mark unseen slots skipped.
- Apply batches after saving the baseline. Repeat [draft checks](../../../docs/typing-session.md#draft-checks)
  between edits. Investigate every new diagnostic and gap in evidence.
- Reserve the measured generation and check times plus leak and suite time.
  [Regenerate together](../../../docs/typing-session.md#comparison) once and
  [review leaks](../../../docs/typing-session.md#leaks) after that first pass. If time runs out, mark checks pending.
  Only run a third generation to verify repairs for lost types or new errors.
  Keep any unverified repairs separate.

## Traps

- [Candidate](replacements.md) · Drafts missed replacements. Before trusting `.new`, trace test doubles,
  overrides and reflective writes to the reader. If a substitute reaches it, cover both or leave it open.
- Check dynamic calls, circular evidence and indirect losses. Compare positions and full diagnostics.
- Before removing a declaration that matches one generated type, check its other positions.
  [Save the current signatures](../../../docs/typing-session.md#leaks) and run `typing-loss` after regeneration.
  In one trial, all 19 removals lost types even though diagnostics stayed unchanged.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
- [Candidate](empty-input.md) · A draft missed nil from a collection lookup.
  For Array#first, #last or #sample without arguments, check every caller, including tests.
  Unless the array is nonempty or a guard excludes nil, follow nil through each
  forwarded argument. Cover it in the contract or leave the position open.
- When a call returns `untyped` despite known inputs, check the receiver, arguments and block result.
  A missing overload or an `untyped` return declaration can look like a checker limitation.
  Reproduce with the same declarations in both checkers, then compare generated signatures by position.
  A typed expression can still leave the method unsigned when a separate safety check rejects it.
