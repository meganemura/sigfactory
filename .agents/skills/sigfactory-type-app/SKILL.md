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

- Use [typing-list --next](../../../docs/typing-session.md#inventory) to choose each batch.
  Read the sources, draft or skip with a specific reason and record each ID.
  Trial 4 started two leak runs with 86 untouched. Apply this [candidate rule](first-pass.md).
  Finish the pass before leak analysis. Never mark unseen slots skipped.
- After saving the baseline, apply batches and repeat [draft checks](../../../docs/typing-session.md#draft-checks).
  [Compare each overlay](../../../docs/typing-session.md#comparison) with the original tree.
  Preserve existing types, isolate conflicts and flag gaps in evidence.
- Only when no slot is untouched, start [leak analysis](../../../docs/typing-session.md#leaks)
  on a separate copy while tracing callers. Run the suite. Keep the original
  tree fixed and all gains provisional. Stop at minute 60 even mid-pass.

## Traps

- A clean draft can miss dynamic calls, indirect losses and circular evidence.
- A gain can hide a loss. Compare individual positions and full diagnostics.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
