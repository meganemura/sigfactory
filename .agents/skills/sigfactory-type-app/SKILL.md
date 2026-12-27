---
name: sigfactory-type-app
description: Type a Rails application with handwritten RBS and measure supported whole-app coverage in one hour.
---

## Outcome

Reach 95% of results, parameters and instance variables in **60 minutes**.
Keep the original denominator. Stop at the deadline even if checks are unfinished.
Return the signatures, evidence for each claim and reasons for every remaining gap.

## Evidence

At 20, 40 and 60 minutes report typed places and percentage, split into
derived and promised, plus leaking promises over all promises. Mark missing
measurements pending. Keep drafts separate. Count a supported promise
with open leaks as promised. Exclude guesses, broad fillers and known errors.
Verify the exact revision for losses, new diagnostics and test regressions.

## Constraints

Use an [approved isolated test copy](../../../verification/targets/APPROVED_APPS.md).
Prepare gems, caches and the database before timing. Keep reports private.
Preserve behavior, dependencies and checks. Never infer a type from test values.

## Start

Check the Steepfile and enable inference in `config/sigfactory.rb`.
Start the clock and [background generation](../../../docs/typing-session.md#baseline).
While it runs, read callers of shared methods first. Trace arguments to their
producers, then inspect bodies, returns and writes. Draft outside the app.

Reserve generation, check, leak and suite time before dividing the hour.

1. **Write across the whole app.** After saving the baseline, visit every
   [missing slot](../../../docs/typing-session.md#inventory). Write a useful
   promise if you can cite one concrete reason from the body or its callers
   and know no counterexample. Note open paths and move on. Otherwise record
   the blocker. Do not wait for all leaks to close before writing the next type.
2. **Repair the batch.** Use [draft checks](../../../docs/typing-session.md#draft-checks)
   to correct or remove every contradiction. Tackle shared premises first.
   [Regenerate together](../../../docs/typing-session.md#comparison) once,
   [review leaks](../../../docs/typing-session.md#leaks) and run the suite.
   A third generation is only for losses or new errors. Report any
   unfinished checks, existing failures and unresolved premises.

## Traps

- A clean draft can miss dynamic calls, indirect losses and circular evidence.
- A gain can hide a loss. Compare individual positions and full diagnostics.
- Leak analysis can run inference again. Include it in the [run record](../../../docs/typing-session.md#run-record).
