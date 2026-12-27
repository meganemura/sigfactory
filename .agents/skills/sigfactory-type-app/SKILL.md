---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in one hour.
---

## Outcome

Reach 95% of results, parameters and instance variables in **60 minutes**.
Keep the original denominator. Stop at the deadline even if checks are unfinished.
Save signatures and evidence privately after each batch so the user can stop early.

## Evidence

At 20, 40 and 60 minutes record the latest confirmed count and percentage.
Keep draft estimates separate and mark incomplete measurements pending.
Require unchanged scope, no lost types, no new diagnostics or test failures,
and reviewed assumptions on the exact revision. Report existing failures.
Never count broad fillers, unsupported claims or unverified gains.

## Constraints

Use an [approved isolated test copy](../../../verification/targets/APPROVED_APPS.md).
Prepare gems, caches and the database before timing. Keep reports private.
[Candidate](private-reading.md) · Read source, callers and diagnostics directly in the private
workspace. Keep paths, lines and excerpts there. Publish only aggregate counts and percentages.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Progress

Start by naming the stages (startup, inference, drafting, checks), what
survives a stop and the [estimated time left](../../../docs/typing-session.md#timing).
At each stage end, report attempted, skipped and untouched slots, next step and ETA in
one or two lines. Refresh the estimate every two minutes. Explain slips immediately.
Share baseline coverage as soon as available. By minute ten report derived
and promised coverage separately, the number of open assumptions and the
five supporting the most promises. Label drafts provisional and unknowns pending.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`.
Use the start of [background generation](../../../docs/typing-session.md#baseline) as minute zero.
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

- Visit every [missing slot](../../../docs/typing-session.md#inventory) once before leak analysis.
  Draft with evidence or skip with a specific reason. Keep moving through the list.
- After saving the baseline, apply batches and repeat [draft checks](../../../docs/typing-session.md#draft-checks).
  [Compare each overlay](../../../docs/typing-session.md#comparison) with the original tree.
  Preserve existing types, isolate conflicts and flag gaps in evidence.
- Only when no slot is untouched, start [leak analysis](../../../docs/typing-session.md#leaks)
  on a separate copy. Run the suite. Keep both trees fixed and gains provisional.
  [Candidate](during-analysis.md) · Trial 5 waited 648 seconds during the last run and missed nil.
  While analysis runs, recheck each frozen claim against the original Ruby and its callers.
  Start with new diagnostics. Follow nil through operators and branches. Record counterexamples
  or missing evidence privately outside both copies. Stop at minute 60 even mid-pass.

## Traps

- A clean draft can miss dynamic calls, indirect losses and circular evidence.
- A gain can hide a loss. Compare individual positions and full diagnostics.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
