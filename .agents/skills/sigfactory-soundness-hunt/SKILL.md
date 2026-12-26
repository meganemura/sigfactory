---
name: sigfactory-soundness-hunt
description: Reproduce and repair a type that excludes a real Ruby value, or investigate a soundness queue item.
---

## Outcome

Trace one suspect type to a runtime witness. Preserve a regression, fix the narrowest unsupported premise when assigned to repair it, obtain independent review and replay after integration.

## Evidence

`bundle exec bin/probe CASES.rb` should reproduce HOLE on base and pass after repair. Check adjacent spellings and a typed positive control. Run `bundle exec bin/test` and quantify lost precision with `bin/typediff BASE.json HEAD.json`. Report scope and untested paths. Give the author the case file, source, emitted type and runtime value for a forward fix.
For crashes, preserve the failing command and require normal completion on both checkers. Check annotations as well as returns. For leak repairs compare subject and location against a valid control, add a regression and request independent judgment.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Separate hunt-only findings from authorized corrections. Keep cases under `test/probes/`. Never suppress a mismatch or broaden inference to recover a count.

## Start

Read `test/probes/README.md`, `bin/probe` and the changed module. For queue work run `ruby bin/queue soundness next --claim --as NAME`. See [field notes](references/cases.md) for examples.

## Shared tuples

When a guard tracks changes to a tuple inside an array, repeat the probe with parallel assignment. Slice the outer array and shift the inner tuple through the slice. Compare with a direct shift, a single assignment and a read-only slice. Use distinct element classes so the change is visible in the result.

## Traps

- A missed matcher alone does not demonstrate an emitted wrong type. Record signature and actual value separately.
- Use distinct local `SIGFACTORY_PROBE_CACHE` directories for nested copies. Git can identify both as the parent.
