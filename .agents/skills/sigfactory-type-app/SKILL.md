---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in one hour.
---

## Outcome

Reach 95% of results, parameters and instance variables in **60 minutes**.
Keep the original denominator. Stop at the deadline even if checks are unfinished.
Return the signatures, evidence for each claim and reasons for every remaining gap.

## Evidence

At 20, 40 and 60 minutes record the latest confirmed count and percentage.
Keep draft estimates separate. Use “pending” when no baseline exists.
Require unchanged scope, no lost types, no new diagnostics or test failures,
and reviewed assumptions on the exact revision. Report existing failures.
Never count broad fillers, unsupported claims or unverified gains.

## Constraints

Work in a reversible, isolated test copy of your own app. Keep the original untouched.
Prepare gems, caches and the database before timing. Keep reports private.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`.
Start the clock and [background generation](../../../docs/typing-session.md#1-establish-the-baseline-once).
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

- Match notes to every [missing slot](../../../docs/typing-session.md#inventory).
  Record a declaration with evidence or a specific blocker for each.
- Apply batches after saving the baseline. Repeat [draft checks](../../../docs/typing-session.md#draft-checks)
  between edits. Investigate every new diagnostic and gap in evidence.
- Reserve the measured generation and check times plus leak and suite time.
  [Regenerate together](../../../docs/typing-session.md#comparison) once and
  [review leaks](../../../docs/typing-session.md#leaks) while time remains.
  Only run a third generation to verify repairs for lost types or new errors.
  Keep any unverified repairs separate.

## Traps

- A clean draft can miss dynamic calls, indirect losses and circular evidence.
- A gain can hide a loss. Compare individual positions and full diagnostics.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
